from __future__ import annotations

import re
from typing import Any


def _iter_table_rows(raw_data: dict[str, Any]) -> list[list[str]]:
    rows: list[list[str]] = []
    for table in raw_data.get("tables") or []:
        if not isinstance(table, list):
            continue
        for row in table:
            if not isinstance(row, list):
                continue
            cleaned = [str(cell).strip() for cell in row if str(cell).strip()]
            if cleaned:
                rows.append(cleaned)
    return rows


def _extract_kv_pairs(rows: list[list[str]]) -> dict[str, str]:
    kv: dict[str, str] = {}
    for row in rows:
        if len(row) == 2:
            k = row[0].rstrip("：:")
            kv[k] = row[1]
        elif len(row) >= 4 and len(row) % 2 == 0:
            for i in range(0, len(row), 2):
                k = row[i].rstrip("：:")
                if k and len(k) <= 16:
                    kv[k] = row[i + 1]
    return kv


def normalize_health_payload(metric: str, raw_data: dict[str, Any]) -> dict[str, Any]:
    """将健康云返回的原始 HTML 表格数组清洗为前端可直接渲染的结构化摘要。"""
    rows = _iter_table_rows(raw_data)
    kv = _extract_kv_pairs(rows)

    notices: list[str] = []
    records: list[list[str]] = []
    for row in rows:
        joined = " ".join(row)
        if any(k in joined for k in ("尚未开放", "暂无", "未查询到", "提示", "注意")):
            notices.append(joined)
        elif len(row) >= 3:
            records.append(row)

    return {
        "metric": metric,
        "title": str(raw_data.get("title") or ""),
        "student_name": kv.get("姓名") or kv.get("学生姓名") or "",
        "student_no": kv.get("学号") or kv.get("学工号") or "",
        "class_name": kv.get("班级") or kv.get("专业班级") or "",
        "college": kv.get("学院") or kv.get("院系") or "",
        "notice": "；".join(dict.fromkeys(notices)),
        "kv_fields": kv,
        "records": records[:50],
    }


def normalize_network_payload(raw_data: dict[str, Any]) -> dict[str, Any]:
    """将校园网费自助平台返回的原始表格清洗为余额、套餐与状态摘要。"""
    rows = _iter_table_rows(raw_data)
    kv = _extract_kv_pairs(rows)

    balance = ""
    package = ""
    status = ""
    for k, v in kv.items():
        if not balance and any(w in k for w in ("余额", "剩余金额", "金额")):
            balance = v
        if not package and any(w in k for w in ("套餐", "资费", "计费")):
            package = v
        if not status and any(w in k for w in ("状态", "在线")):
            status = v

    if not balance:
        for row in rows:
            m = re.search(r"(\d+(?:\.\d+)?)\s*元", " ".join(row))
            if m:
                balance = f"{m.group(1)}元"
                break

    return {
        "url": str(raw_data.get("url") or ""),
        "balance": balance,
        "package": package,
        "status": status,
        "kv_fields": kv,
        "records": [r for r in rows if len(r) >= 3][:30],
    }
