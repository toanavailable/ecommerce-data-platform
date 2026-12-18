"""Cấu hình chung của pipeline (Lab 5 bước 4).

- Giá trị lấy từ biến môi trường / file .env ở gốc repo (.env không commit, mẫu ở .env.example).
- Không hard-code secret: mật khẩu DB và API key không có giá trị mặc định trong code.
- Mọi đường dẫn tính từ gốc repo, nên chạy từ thư mục nào cũng ra cùng một chỗ.
"""
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import quote_plus
import os

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / '.env')


def _database_url() -> str:
    """DATABASE_URL nếu có; nếu không thì ghép từ POSTGRES_*. Thiếu mật khẩu thì để trống, không đoán."""
    url = os.getenv('DATABASE_URL')
    if url:
        return url
    user = os.getenv('POSTGRES_USER', 'de_user')
    password = quote_plus(os.getenv('POSTGRES_PASSWORD', ''))
    host = os.getenv('POSTGRES_HOST', 'localhost')
    port = os.getenv('POSTGRES_PORT', '5432')
    db = os.getenv('POSTGRES_DB', 'ecommerce')
    return f'postgresql+psycopg://{user}:{password}@{host}:{port}/{db}'


@dataclass(frozen=True)
class Settings:
    root: Path = ROOT
    # repr=False: in/log object Settings không làm lộ secret
    database_url: str = field(default_factory=_database_url, repr=False)
    api_url: str = field(default_factory=lambda: os.getenv('MOCK_API_URL', 'http://localhost:8000'))
    api_key: str = field(default_factory=lambda: os.getenv('MOCK_API_KEY', ''), repr=False)
    log_level: str = field(default_factory=lambda: os.getenv('LOG_LEVEL', 'INFO').upper())
    # Datetime trong file không ghi offset thì hiểu theo giờ VN (giống timezone của các script SQL)
    source_timezone: str = field(default_factory=lambda: os.getenv('SOURCE_TIMEZONE', 'Asia/Ho_Chi_Minh'))

    incremental_dir: Path = ROOT / 'data' / 'incremental'
    raw_dir: Path = ROOT / 'data' / 'raw'
    staging_dir: Path = ROOT / 'data' / 'staging'
    reject_dir: Path = ROOT / 'data' / 'reject'
    logs_dir: Path = ROOT / 'logs'
    metadata_dir: Path = ROOT / 'metadata'
    report_dir: Path = ROOT / 'reports'

    def ensure_dirs(self) -> None:
        for path in (self.raw_dir, self.staging_dir, self.reject_dir,
                     self.logs_dir, self.metadata_dir, self.report_dir):
            path.mkdir(parents=True, exist_ok=True)


SETTINGS = Settings()
