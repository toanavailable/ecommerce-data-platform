"""Lab 5: kiểm tra extract, profile, normalize.  Chạy: python -m pytest -q"""
import json

import pandas as pd
import pytest

from src.config import SETTINGS
from src.extract_files import DATASETS, PRIMARY_KEYS, profile, read_dataset, read_folder
from src.transform import normalize, parse_failures

BATCH = SETTINGS.incremental_dir / 'day_2026-07-01'
EXPECTED_ROWS = {'customers': 100, 'products': 50, 'orders': 600, 'order_items': 1533, 'payments': 536}


# ---------- Bước 1-2: đọc 5 dataset của batch và profile ----------
@pytest.fixture(scope='module')
def batch():
    return read_folder(BATCH)


def test_read_all_five_datasets(batch):
    assert tuple(batch) == DATASETS


@pytest.mark.parametrize('name', DATASETS)
def test_profile_matches_clean_batch(batch, name):
    prof = profile(batch[name], key=PRIMARY_KEYS[name])
    assert prof['rows'] == EXPECTED_ROWS[name]
    assert prof['missing_total'] == 0
    assert prof['duplicate_rows'] == 0
    assert prof['duplicate_keys'] == 0


def test_csv_keeps_leading_zero(batch):
    assert batch['customers']['phone'].str.startswith('0').all()


def test_json_values_read_as_text(batch):
    assert batch['payments']['amount'].iloc[0] == '19156500.00'


def test_missing_file_and_bad_type(tmp_path):
    with pytest.raises(FileNotFoundError):
        read_dataset(tmp_path / 'customers.csv')
    (tmp_path / 'x.txt').write_text('a')
    with pytest.raises(ValueError):
        read_dataset(tmp_path / 'x.txt')
    (tmp_path / 'bad.json').write_text('{not json')
    with pytest.raises(ValueError):
        read_dataset(tmp_path / 'bad.json')


def test_folder_missing_dataset(tmp_path):
    (tmp_path / 'customers_daily.csv').write_text('customer_id\nCUS1\n')
    with pytest.raises(FileNotFoundError, match='thiếu dataset'):
        read_folder(tmp_path)


def test_profile_counts_missing_and_duplicates():
    df = pd.DataFrame({'id': ['A', 'A', 'B', None], 'v': ['1', '1', None, None]})
    prof = profile(df, key='id')
    assert prof['rows'] == 4
    assert prof['missing'] == {'id': 1, 'v': 2}
    assert prof['duplicate_rows'] == 1
    assert prof['duplicates'] == 1          # key giống đáp án
    assert prof['duplicate_keys'] == 1


# ---------- Bước 3: normalize ----------
@pytest.fixture
def dirty():
    return pd.DataFrame({
        ' Customer ID ': [' cus000001 ', 'CUS000002', 'CUS000003'],
        'Email': ['  User01@Example.COM ', 'a@b.vn', 'NULL'],
        'Phone': ['0955 750 088', '0918.497.333', None],
        'Status': [' Active', 'INACTIVE', 'active '],
        'Payment-Method': ['Bank Transfer', 'e-wallet', 'CARD'],
        'customer_segment': ['gold', 'PLATINUM', 'Silver'],
        'amount': ['19156500.00', 'abc', ' 10.5 '],
        'quantity': ['2', '1.5', '3'],
        'order_date': ['2026-07-01T18:57:00+07:00', '2026-07-01 08:00:00', '31/02/2026'],
    })


def test_normalize_does_not_modify_input(dirty):
    before = dirty.copy(deep=True)
    normalize(dirty)
    pd.testing.assert_frame_equal(dirty, before)


def test_normalize_columns_text_enums(dirty):
    out = normalize(dirty)
    assert list(out.columns) == ['customer_id', 'email', 'phone', 'status', 'payment_method',
                                 'customer_segment', 'amount', 'quantity', 'order_date']
    assert out['customer_id'].tolist() == ['CUS000001', 'CUS000002', 'CUS000003']
    assert out['email'].tolist()[:2] == ['user01@example.com', 'a@b.vn']
    assert pd.isna(out['email'].iloc[2])                       # 'NULL' -> missing
    assert out['phone'].tolist()[:2] == ['0955750088', '0918497333']
    assert out['status'].tolist() == ['active', 'inactive', 'active']
    assert out['payment_method'].tolist() == ['bank_transfer', 'e_wallet', 'card']
    assert out['customer_segment'].tolist() == ['Gold', 'Platinum', 'Silver']


def test_normalize_numeric_and_parse_failures(dirty):
    out = normalize(dirty)
    assert out['amount'].iloc[0] == 19156500.00 and out['amount'].iloc[2] == 10.5
    assert pd.isna(out['amount'].iloc[1])                      # 'abc' -> NaN, không đoán
    assert out['quantity'].iloc[0] == 2 and pd.isna(out['quantity'].iloc[1])   # 1.5 không làm tròn
    assert parse_failures(dirty, out) == {'amount': 1, 'quantity': 1, 'order_date': 1}


def test_normalize_datetime_timezone(dirty):
    out = normalize(dirty)
    assert str(out['order_date'].dt.tz) == 'UTC'
    assert out['order_date'].iloc[0] == pd.Timestamp('2026-07-01 11:57', tz='UTC')   # +07:00 -> UTC
    assert out['order_date'].iloc[1] == pd.Timestamp('2026-07-01 01:00', tz='UTC')   # không offset = giờ VN
    assert pd.isna(out['order_date'].iloc[2])                                        # ngày không tồn tại -> NaT


def test_batch_normalize_no_parse_failures(batch):
    for name, raw in batch.items():
        clean = normalize(raw)
        assert len(clean) == len(raw)
        assert parse_failures(raw, clean) == {}, name


def test_json_nested_and_wrapped(tmp_path):
    path = tmp_path / 'payments.json'
    path.write_text(json.dumps({'data': [{'payment_id': 'PAY1', 'meta': {'bank': 'VCB'}, 'amount': 10}]}))
    df = read_dataset(path)
    assert list(df.columns) == ['payment_id', 'amount', 'meta.bank']
    assert df['amount'].iloc[0] == '10'
