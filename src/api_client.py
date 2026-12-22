"""HTTP client cho mock API (Lab 6 bước 2-3): API key, timeout, raise_for_status, bounded retry, pagination.

Quy tắc retry:
- Lỗi tạm thời (timeout, mất kết nối, HTTP 429 / 5xx): thử lại tối đa max_retries lần, chờ 0.5s, 1s, 2s...
- Lỗi phía client (401 sai key, 400 tham số sai, 404...): KHÔNG retry, dừng ngay với ApiError rõ ràng,
  vì gọi lại cũng sai y như vậy.
"""
import time

import requests

from .config import SETTINGS
from .logger import get_logger

log = get_logger('api')

RETRYABLE_STATUS = {429, 500, 502, 503, 504}
MAX_PAGES = 10_000          # chặn vòng lặp vô hạn nếu API trả has_next=true mãi


class ApiError(RuntimeError):
    """Lỗi gọi API không thể tự khắc phục bằng retry."""


def _session() -> requests.Session:
    if not SETTINGS.api_key:
        raise ApiError('chưa cấu hình MOCK_API_KEY (.env)')
    session = requests.Session()
    session.headers.update({'X-API-Key': SETTINGS.api_key, 'Accept': 'application/json'})
    return session


def get_json(session, resource, params, timeout=10, max_retries=3, backoff=0.5):
    """GET một trang -> (payload dict, body gốc dạng text để lưu RAW).
    Lỗi tạm thời thì retry có giới hạn; lỗi client thì raise ApiError ngay."""
    url = f"{SETTINGS.api_url.rstrip('/')}/{resource}"
    for attempt in range(1, max_retries + 2):          # 1 lần gọi đầu + max_retries lần thử lại
        try:
            response = session.get(url, params=params, timeout=timeout)
            if response.status_code in RETRYABLE_STATUS:
                raise requests.HTTPError(f'{response.status_code} tạm thời', response=response)
            response.raise_for_status()
            return response.json(), response.text
        except requests.HTTPError as exc:
            status = exc.response.status_code if exc.response is not None else None
            if status not in RETRYABLE_STATUS:
                detail = exc.response.text[:200] if exc.response is not None else ''
                raise ApiError(f'{resource} {params}: HTTP {status} {detail}') from exc
            error = exc
        except (requests.Timeout, requests.ConnectionError) as exc:
            error = exc
        except ValueError as exc:                        # body không phải JSON
            raise ApiError(f'{resource} {params}: response không phải JSON') from exc

        if attempt > max_retries:
            raise ApiError(f'{resource} {params}: hết {max_retries} lần retry ({error})') from error
        wait = backoff * 2 ** (attempt - 1)
        log.warning('%s page=%s lỗi tạm thời (%s), retry %d/%d sau %.1fs',
                    resource, params.get('page'), type(error).__name__, attempt, max_retries, wait)
        time.sleep(wait)


def iter_pages(resource, updated_after=None, page_size=100, timeout=10, max_retries=3):
    """Yield (payload, body gốc) từng trang cho tới khi has_next=false. payload có page, total, has_next, data."""
    session = _session()
    page = 1
    while True:
        params = {'page': page, 'page_size': page_size}
        if updated_after:
            params['updated_after'] = updated_after
        payload, body = get_json(session, resource, params, timeout=timeout, max_retries=max_retries)
        if not isinstance(payload.get('data'), list) or 'has_next' not in payload:
            raise ApiError(f'{resource} page={page}: thiếu trường data/has_next')
        yield payload, body
        if not payload['has_next']:
            return
        page += 1
        if page > MAX_PAGES:
            raise ApiError(f'{resource}: vượt {MAX_PAGES} trang, dừng để tránh lặp vô hạn')


def fetch_all_pages(resource, updated_after=None, page_size=100, timeout=10, max_retries=3):
    """Lấy toàn bộ record của một resource; kiểm tra số record lấy được = total API báo."""
    records, total, pages = [], None, 0
    for payload, _ in iter_pages(resource, updated_after, page_size, timeout, max_retries):
        records.extend(payload['data'])
        total = payload.get('total', total)
        pages += 1
    if total is not None and len(records) != total:
        raise ApiError(f'{resource}: lấy được {len(records)} record nhưng API báo total={total}')
    log.info('fetch %s: pages=%d records=%d', resource, pages, len(records))
    return records
