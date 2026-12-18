"""Logging dùng chung (Lab 5 bước 5).

Mỗi dòng log: timestamp | level | component | message, ghi ra console và logs/pipeline.log.
Không log secret: chỉ log tên file, số dòng, thời gian, lỗi.
"""
import logging
import sys

from .config import SETTINGS

LOG_FORMAT = '%(asctime)s | %(levelname)-7s | %(name)s | %(message)s'
DATE_FORMAT = '%Y-%m-%dT%H:%M:%S%z'
LOG_FILE = SETTINGS.logs_dir / 'pipeline.log'


def get_logger(name='pipeline'):
    logger = logging.getLogger(name)
    if logger.handlers:          # gọi nhiều lần không nhân đôi handler (không in log 2 lần)
        return logger
    SETTINGS.logs_dir.mkdir(parents=True, exist_ok=True)
    logger.setLevel(SETTINGS.log_level)
    formatter = logging.Formatter(LOG_FORMAT, datefmt=DATE_FORMAT)

    console = logging.StreamHandler(sys.stdout)
    console.setFormatter(formatter)
    file_handler = logging.FileHandler(LOG_FILE, encoding='utf-8')   # append: giữ lịch sử các lần chạy
    file_handler.setFormatter(formatter)

    logger.addHandler(console)
    logger.addHandler(file_handler)
    logger.propagate = False
    return logger
