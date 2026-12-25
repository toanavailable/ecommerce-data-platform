"""Lab 7: schema / business / integrity validators + DQ report.

Bổ sung cho tests/test_validators_public.py. Không cần PostgreSQL: chỉ test hàm thuần.
Chạy: python -m pytest -q
"""
import pandas as pd
import pytest

from src.quality_report import build_report
from src.validators.business_validator import split_valid_invalid
from src.validators.integrity_validator import split_cross_table_invalid
from src.validators.schema_validator import validate_schema


def customer(**kw):
    row = {'customer_id': 'CUS1', 'full_name': 'A', 'email': 'a@b.com', 'status': 'active'}
    row.update(kw)
    return row


def item(**kw):
    row = {'order_item_id': 'I1', 'order_id': 'O1', 'product_id': 'P1', 'quantity': 2,
           'unit_price': 100, 'discount_amount': 0}
    row.update(kw)
    return row


def order(**kw):
    row = {'order_id': 'O1', 'customer_id': 'C1', 'order_date': '2026-07-01T10:00:00+07:00',
           'status': 'completed', 'channel': 'web', 'order_total': 100}
    row.update(kw)
    return row


def payment(**kw):
    row = {'payment_id': 'PAY1', 'order_id': 'O1', 'payment_date': '2026-07-01T12:00:00+07:00',
           'payment_method': 'card', 'payment_status': 'success', 'amount': 100}
    row.update(kw)
    return row


def codes(reject):
    return reject['error_code'].tolist()


# ---------- 10 case tối thiểu theo slide ----------
def test_invalid_email():
    valid, reject = split_valid_invalid('customers', pd.DataFrame([customer(email='not-an-email')]))
    assert len(valid) == 0 and codes(reject) == ['INVALID_EMAIL']


@pytest.mark.parametrize('blank', [None, '', '   ', 'null', 'N/A'])
def test_missing_required_field(blank):
    valid, reject = split_valid_invalid('customers', pd.DataFrame([customer(full_name=blank)]))
    assert len(valid) == 0 and 'MISSING_REQUIRED' in reject.iloc[0].error_code


def test_duplicate_id_conflicting_rows_both_quarantined():
    df = pd.DataFrame([customer(full_name='A'), customer(full_name='B', email='b@b.com'),
                       customer(customer_id='CUS2')])
    valid, reject = split_valid_invalid('customers', df)
    assert valid['customer_id'].tolist() == ['CUS2']            # không tự chọn A hay B
    assert codes(reject) == ['DUPLICATE_ID', 'DUPLICATE_ID']


def test_exact_duplicate_row_keeps_one():
    df = pd.DataFrame([customer(), customer()])
    valid, reject = split_valid_invalid('customers', df)
    assert len(valid) == 1 and codes(reject) == ['DUPLICATE_ROW']


def test_negative_price():
    df = pd.DataFrame([{'product_id': 'P1', 'category_id': 'C1', 'product_name': 'X', 'unit_price': 10,
                        'cost_price': -5, 'status': 'active'}])
    _, reject = split_valid_invalid('products', df)
    assert codes(reject) == ['NEGATIVE_PRICE']


@pytest.mark.parametrize('qty', [0, -1, '1.5', 'abc'])
def test_invalid_quantity(qty):
    _, reject = split_valid_invalid('order_items', pd.DataFrame([item(quantity=qty)]))
    assert 'INVALID_QUANTITY' in reject.iloc[0].error_code


def test_negative_discount():
    _, reject = split_valid_invalid('order_items', pd.DataFrame([item(discount_amount=-1)]))
    assert codes(reject) == ['NEGATIVE_DISCOUNT']


def test_discount_greater_than_gross():
    valid, reject = split_valid_invalid('order_items', pd.DataFrame([item(discount_amount=200),
                                                                     item(order_item_id='I2', discount_amount=201)]))
    assert valid['order_item_id'].tolist() == ['I1']           # = gross vẫn hợp lệ
    assert codes(reject) == ['INVALID_DISCOUNT']


def test_invalid_order_status():
    _, reject = split_valid_invalid('orders', pd.DataFrame([order(status='done')]))
    assert codes(reject) == ['INVALID_STATUS']


def test_invalid_channel():
    _, reject = split_valid_invalid('orders', pd.DataFrame([order(channel='tiktok')]))
    assert codes(reject) == ['INVALID_CHANNEL']


def test_negative_payment_amount():
    _, reject = split_valid_invalid('payments', pd.DataFrame([payment(amount='-500')]))
    assert codes(reject) == ['NEGATIVE_AMOUNT']


def test_invalid_payment_status():
    _, reject = split_valid_invalid('payments', pd.DataFrame([payment(payment_status='paid')]))
    assert codes(reject) == ['INVALID_STATUS']


# ---------- Rule khác ----------
def test_bad_date():
    _, reject = split_valid_invalid('orders', pd.DataFrame([order(order_date='bad-date')]))
    assert codes(reject) == ['BAD_DATE']


def test_format_noise_is_fixed_not_rejected():
    df = pd.DataFrame([order(status=' COMPLETED ', channel='Mobile App', order_id=' o1 ')])
    valid, reject = split_valid_invalid('orders', df)
    assert len(reject) == 0
    assert valid.iloc[0][['order_id', 'status', 'channel']].tolist() == ['O1', 'completed', 'mobile_app']


def test_multiple_errors_on_one_row_and_raw_values_kept():
    df = pd.DataFrame([payment(amount='-1', payment_status='paid')])
    _, reject = split_valid_invalid('payments', df)
    assert set(reject.iloc[0].error_code.split(';')) == {'NEGATIVE_AMOUNT', 'INVALID_STATUS'}
    assert reject.iloc[0].amount == '-1' and reject.iloc[0].payment_status == 'paid'   # giá trị gốc


def test_id_format_only_when_enabled():
    df = pd.DataFrame([customer(customer_id='CUS1')])
    assert len(split_valid_invalid('customers', df)[1]) == 0
    _, reject = split_valid_invalid('customers', df, check_id_format=True)
    assert codes(reject) == ['INVALID_ID_FORMAT']


def test_updated_before_created():
    df = pd.DataFrame([customer(created_at='2026-07-02T00:00:00+07:00', updated_at='2026-07-01T00:00:00+07:00')])
    _, reject = split_valid_invalid('customers', df)
    assert codes(reject) == ['UPDATED_BEFORE_CREATED']


def test_input_equals_valid_plus_rejected_and_index_kept():
    df = pd.DataFrame([customer(customer_id=f'CUS{i}', email=f'u{i}@x.com') for i in range(5)]
                      + [customer(customer_id='CUS9', email='bad')])
    valid, reject = split_valid_invalid('customers', df)
    assert len(valid) + len(reject) == len(df)
    assert sorted(valid.index.tolist() + reject.index.tolist()) == df.index.tolist()


# ---------- Schema ----------
def test_schema_missing_column_raises():
    with pytest.raises(ValueError, match=r"orders: thiếu cột bắt buộc \['order_total'\]"):
        validate_schema('orders', pd.DataFrame([order()]).drop(columns=['order_total']))


def test_schema_ok_with_header_noise():
    df = pd.DataFrame([customer()]).rename(columns={'customer_id': ' Customer ID '})
    assert validate_schema('customers', df) is True


# ---------- Cross-table ----------
def test_missing_references():
    df = pd.DataFrame([item(), item(order_item_id='I2', order_id='O9'), item(order_item_id='I3', product_id='P9')])
    valid, reject = split_cross_table_invalid('order_items', df, {'orders': {'O1'}, 'products': {'P1'}})
    assert valid['order_item_id'].tolist() == ['I1']
    assert codes(reject) == ['MISSING_REFERENCE', 'MISSING_REFERENCE']
    assert 'order_id=O9' in reject.iloc[0].error_message and 'product_id=P9' in reject.iloc[1].error_message


def test_order_customer_and_product_category_reference():
    _, reject = split_cross_table_invalid('orders', pd.DataFrame([order(customer_id='CUS999999')]), {'C1'})
    assert codes(reject) == ['MISSING_REFERENCE']
    products = pd.DataFrame([{'product_id': 'P1', 'category_id': 'CAT999'}])
    _, reject = split_cross_table_invalid('products', products, {'categories': {'CAT001'}})
    assert codes(reject) == ['MISSING_REFERENCE']


def test_payment_before_order():
    df = pd.DataFrame([payment(), payment(payment_id='PAY2', payment_date='2025-01-01T00:00:00+07:00')])
    valid, reject = split_cross_table_invalid('payments', df, {'orders': {'O1'}},
                                              order_dates={'O1': '2026-07-01T10:00:00+07:00'})
    assert valid['payment_id'].tolist() == ['PAY1'] and codes(reject) == ['PAYMENT_BEFORE_ORDER']


def test_duplicate_email_against_core():
    df = pd.DataFrame([customer(customer_id='CUS2', email='taken@x.com'), customer(email='own@x.com')])
    _, reject = split_cross_table_invalid('customers', df, {'emails': {'taken@x.com': 'CUS7', 'own@x.com': 'CUS1'}})
    assert codes(reject) == ['DUPLICATE_EMAIL'] and reject.iloc[0].customer_id == 'CUS2'


# ---------- DQ report ----------
def test_report_invariant_and_file(tmp_path):
    stats = [{'dataset': 'orders', 'input': 10, 'valid': 8, 'rejected': 2, 'inserted': 5, 'updated': 1,
              'error_counts': {'BAD_DATE': 1, 'INVALID_STATUS': 1}}]
    report = build_report(stats, run_id='r1', out_dir=tmp_path)
    row = report.iloc[0]
    assert (row.valid_rate, row.inserted_or_updated, row.top_error) == (0.8, 6, 'BAD_DATE')
    saved = pd.read_csv(tmp_path / 'dq_report_r1.csv')
    assert saved.loc[0, 'input'] == saved.loc[0, 'valid'] + saved.loc[0, 'rejected']


def test_report_rejects_broken_invariant(tmp_path):
    with pytest.raises(ValueError, match='Input 10 != Valid 8 \\+ Rejected 1'):
        build_report([{'dataset': 'orders', 'input': 10, 'valid': 8, 'rejected': 1}], 'r2', tmp_path)
    assert not (tmp_path / 'dq_report_r2.csv').exists()
