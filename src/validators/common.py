"""Phần dùng chung của các validator: gom lỗi theo dòng và tách valid / reject.

Mỗi dòng có thể vi phạm nhiều rule; error_code là các mã nối bằng ';' (ổn định, đọc được),
error_message giải thích từng lỗi theo cùng thứ tự.
"""
import pandas as pd


class ErrorCollector:
    def __init__(self, index):
        self._index = index
        self._codes = {i: [] for i in index}
        self._messages = {i: [] for i in index}

    def add(self, mask, code, message):
        """mask: Series bool (NA coi như False). message: chuỗi, hoặc hàm(index) -> chuỗi."""
        if not isinstance(mask, pd.Series):
            mask = pd.Series(mask, index=self._index)
        mask = mask.astype('boolean').fillna(False).astype(bool)
        for i in mask.index[mask.to_numpy()]:
            if code in self._codes[i] and not callable(message):
                continue
            self._codes[i].append(code)
            self._messages[i].append(message(i) if callable(message) else message)

    def failed_index(self):
        return [i for i, codes in self._codes.items() if codes]

    def split(self, valid_source: pd.DataFrame, reject_source: pd.DataFrame):
        """valid = dòng không lỗi lấy từ valid_source; reject = dòng lỗi lấy từ reject_source + error_code/message."""
        failed = self.failed_index()
        valid = valid_source.drop(index=failed)
        reject = reject_source.loc[failed].copy()
        reject['error_code'] = [';'.join(dict.fromkeys(self._codes[i])) for i in failed]
        reject['error_message'] = ['; '.join(self._messages[i]) for i in failed]
        return valid, reject


def text_of(series: pd.Series) -> pd.Series:
    """Giá trị dạng chuỗi đã strip; rỗng -> NA (dùng để hiển thị giá trị gốc trong message)."""
    s = series.astype('string').str.strip()
    return s.mask(s == '')
