"""Lab 6: api_client (retry, pagination), state (watermark), load_postgres (helper).

Không cần mock-api hay PostgreSQL đang chạy: HTTP được giả lập bằng monkeypatch.
Kiểm tra end-to-end với API và database thật: docs/evidence/session06/.
Chạy: python -m pytest -q
"""
import json

import pandas as pd
import pytest
import requests

import src.api_client as api
from src import state as st
from src.load_postgres import _to_copy_value, dedupe_latest


class FakeResponse:
    def __init__(self, status=200, payload=None, headers=None):
        self.status_code = status
        self.headers = headers or {}
        self._payload = payload
        self.text = json.dumps(payload) if payload is not None else 'error'

    def json(self):
        return self._payload

    def raise_for_status(self):
        if self.status_code >= 400:
            raise requests.HTTPError(f'{self.status_code}', response=self)


@pytest.fixture
def fake_api(monkeypatch):
    """Giả lập API: trả lần lượt các response trong `queue`, ghi lại params của từng lần gọi."""
    calls, queue = [], []

    def fake_get(self, url, params=None, timeout=None):
        calls.append({'url': url, 'params': dict(params or {}), 'timeout': timeout})
        item = queue.pop(0)
        if isinstance(item, Exception):
            raise item
        return item

    monkeypatch.setattr(requests.Session, 'get', fake_get)
    monkeypatch.setattr(api.time, 'sleep', lambda s: None)          # không chờ thật khi retry
    return calls, queue


def page(n, rows, total, has_next):
    return FakeResponse(200, {'page': n, 'page_size': 2, 'total': total, 'has_next': has_next, 'data': rows})


# ---------- Pagination ----------
def test_pagination_until_has_next_false(fake_api):
    calls, queue = fake_api
    queue += [page(1, [{'id': 1}, {'id': 2}], 5, True), page(2, [{'id': 3}, {'id': 4}], 5, True),
              page(3, [{'id': 5}], 5, False)]
    records = api.fetch_all_pages('orders', page_size=2)
    assert [r['id'] for r in records] == [1, 2, 3, 4, 5]
    assert [c['params']['page'] for c in calls] == [1, 2, 3]
    assert all(c['timeout'] == (3.05, 10) for c in calls)            # luôn có timeout (connect, read)


def test_updated_after_is_sent(fake_api):
    calls, queue = fake_api
    queue.append(page(1, [], 0, False))
    api.fetch_all_pages('orders', updated_after='2026-07-01T00:00:00+00:00')
    assert calls[0]['params']['updated_after'] == '2026-07-01T00:00:00+00:00'


def test_total_mismatch_raises(fake_api):
    _, queue = fake_api
    queue.append(page(1, [{'id': 1}], 3, False))
    with pytest.raises(api.ApiError, match='total=3'):
        api.fetch_all_pages('orders')


def test_missing_has_next_raises(fake_api):
    _, queue = fake_api
    queue.append(FakeResponse(200, {'data': []}))
    with pytest.raises(api.ApiError, match='has_next'):
        api.fetch_all_pages('orders')


# ---------- Retry ----------
def test_wrong_key_401_no_retry(fake_api):
    calls, queue = fake_api
    queue.append(FakeResponse(401, {'detail': 'Invalid API key'}))
    with pytest.raises(api.ApiError, match='401'):
        api.fetch_all_pages('orders')
    assert len(calls) == 1                                            # lỗi client: không gọi lại


def test_transient_errors_retried_then_success(fake_api):
    calls, queue = fake_api
    queue += [FakeResponse(503), requests.Timeout('slow'), requests.ConnectionError('down'),
              page(1, [{'id': 1}], 1, False)]
    assert api.fetch_all_pages('orders', max_retries=3) == [{'id': 1}]
    assert len(calls) == 4


def test_retry_is_bounded(fake_api):
    calls, queue = fake_api
    queue += [FakeResponse(500)] * 10
    with pytest.raises(api.ApiError, match='hết 3 lần retry'):
        api.fetch_all_pages('orders', max_retries=3)
    assert len(calls) == 4                                            # 1 lần đầu + 3 lần retry


def test_429_waits_retry_after_seconds(fake_api, monkeypatch):
    calls, queue = fake_api
    waits = []
    monkeypatch.setattr(api.time, 'sleep', waits.append)
    queue += [FakeResponse(429, headers={'Retry-After': '7'}), FakeResponse(503),
              page(1, [{'id': 1}], 1, False)]
    assert api.fetch_all_pages('orders', max_retries=3) == [{'id': 1}]
    assert waits == [7.0, 1.0]           # lần 1 theo server; lần 2 không có header -> backoff 0.5*2


def test_retry_after_parsing():
    assert api.retry_after_seconds(FakeResponse(429, headers={'Retry-After': '3600'})) == api.MAX_RETRY_AFTER
    assert api.retry_after_seconds(FakeResponse(429, headers={'Retry-After': '-5'})) == 0.0
    assert api.retry_after_seconds(FakeResponse(429, headers={'Retry-After': 'abc'})) is None
    assert api.retry_after_seconds(FakeResponse(429)) is None
    past = 'Wed, 21 Oct 2015 07:28:00 GMT'                            # HTTP-date đã qua -> không chờ
    assert api.retry_after_seconds(FakeResponse(503, headers={'Retry-After': past})) == 0.0


# ---------- Watermark ----------
def test_watermark_only_moves_forward(tmp_path):
    path = tmp_path / 'pipeline_state.json'
    state = st.load_state(path)
    st.advance(state, 'orders', pd.Timestamp('2026-07-01T20:00:00+07:00'), 'r1', 10, 'now')
    st.advance(state, 'orders', pd.Timestamp('2026-06-01T00:00:00+00:00'), 'r2', 5, 'now')   # cũ hơn
    st.save_state(state, path)
    saved = json.loads(path.read_text(encoding='utf-8'))
    assert saved['resources']['orders']['watermark_updated_at'] == '2026-07-01T13:00:00+00:00'
    assert saved['resources']['orders']['last_run_id'] == 'r2'
    assert not path.with_suffix('.json.tmp').exists()


def test_watermark_unchanged_when_no_records(tmp_path):
    state = {'version': 1, 'resources': {'orders': {'watermark_updated_at': '2026-07-01T13:00:00+00:00'}}}
    st.advance(state, 'orders', None, 'r3', 0, 'now')
    assert state['resources']['orders']['watermark_updated_at'] == '2026-07-01T13:00:00+00:00'


# ---------- Load helpers ----------
def test_dedupe_keeps_latest_version():
    df = pd.DataFrame({'order_id': ['A', 'A', 'B'], 'status': ['pending', 'completed', 'pending'],
                       'updated_at': pd.to_datetime(['2026-07-01 08:00', '2026-07-01 09:00', '2026-07-01 08:00'], utc=True)})
    out = dedupe_latest('orders', df)
    assert sorted(out['order_id']) == ['A', 'B']
    assert out.set_index('order_id').loc['A', 'status'] == 'completed'


def test_copy_values():
    assert _to_copy_value(pd.NA) is None and _to_copy_value(float('nan')) is None
    assert _to_copy_value(19156500.0) == '19156500.00'
    assert _to_copy_value(pd.Timestamp('2026-07-01T11:57:00', tz='UTC')) == '2026-07-01T11:57:00+00:00'
    assert _to_copy_value('0955750088') == '0955750088'
