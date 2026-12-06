from __future__ import annotations

import math
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Literal

from pypdf import PdfReader
from sqlalchemy.orm import Session

from app.core.config import BACKEND_ROOT
from app.db.models import KBDocument

PUBLIC_KB_DIR = BACKEND_ROOT / "public_kb"

PUBLIC_HZAU_RULES: list[dict[str, str]] = [
    {
        "doc_title": "华中农业大学本科课程考核管理办法",
        "page_or_sec": "第十九条 · 缓考申请条件",
        "source_url": "https://bksy.hzau.edu.cn/info/1043/4384.htm",
        "text": "因病或其他特殊原因无法参加正常考试的学生，可以在考试前按要求申请缓考。",
    },
    {
        "doc_title": "《华中农业大学本科生手册》学籍管理第19条",
        "page_or_sec": "学籍管理第19条：休学与复学办理流程",
        "text": (
            "休学与复学办理流程：因病或创业等原因无法坚持正常学习的，可申请休学；需提交休学申请表"
            "与诊断或创业等证明材料，经学院审核及教务处审批后办理休学手续。休学期满前应按规定提交复学申请。"
        ),
    },
    {
        "doc_title": "《华中农业大学本科生转专业管理办法》第6条",
        "page_or_sec": "第6条：大二转专业学分绩与考核要求",
        "text": (
            "大二转专业学分绩与考核要求：申请转专业需在校期间无违纪记录，符合转入学院规定的学分绩排名要求，"
            "并参加转入学院组织的面试或笔试考核，考核合格后按要求择优录取。"
        ),
    },
    {
        "doc_title": "《华中农业大学体质健康测试与校园跑规定》",
        "page_or_sec": "校园跑与体测免测条款",
        "text": (
            "每学期需按体育部要求完成规定有效校园跑里程与次数，并参加年度体质健康测试；"
            "因伤病等特殊原因无法参加的，可凭三甲医院或校医院诊断证明申请体测免测。"
        ),
    },
    {
        "doc_title": "《华中农业大学本科选课与退补选管理办法》",
        "page_or_sec": "选课阶段与平台操作",
        "text": (
            "本科选课分预选、正选、退补选三阶段进行，均通过本研教学一体化平台在规定时间内操作完成；"
            "退补选阶段结束后原则上不再受理补选与退课申请。"
        ),
    },
    {
        "doc_title": "《华中农业大学本科生课程考核与成绩管理办法》",
        "page_or_sec": "补考与重修规定",
        "text": (
            "课程考核不合格者可按学校安排参加一次补考，补考仍不合格或旷考、违纪的课程须按规定申请重修；"
            "已获批缓考的课程按正常考核参加考试，成绩如实记载。"
        ),
    },
]

_CJK_RUN_RE = re.compile(r"[\u4e00-\u9fff]+")
_ALNUM_TOKEN_RE = re.compile(r"[a-z0-9]+(?:\.[a-z0-9]+)?")
_CONTROL_CHAR_RE = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
_QUERY_FILLER_RE = re.compile(
    r"((?:请)?(?:查询|查找|检索)?(?:校规知识库|私有知识库|知识库)|请问|一下|怎么|如何|为什么|什么|哪些|多少|可以|能否|是否|应该|想要|想问|如果|的话|怎么办|[的了吗呢啊吧呀哦我你他她它])"
)

# 华农校园口语同义词扩展表（仅在命中明确校园口语意象时扩展，避免对虚构问题误触发）
_CAMPUS_SYNONYMS: list[tuple[tuple[str, ...], str]] = [
    (("发烧", "生病", "住院", "身体不舒服", "去不了考场", "考不了试", "赶不上考试"), "缓考 申请 条件 流程 诊断证明"),
    (("换专业", "改专业", "转院系"), "转专业 管理办法 学分绩 考核"),
    (("暂停学业", "停学", "回家养病"), "休学 复学 办理流程"),
    (("挂科", "没考过", "不及格", "重考"), "补考 重修 课程考核"),
    (("绩点", "学分绩", "均分"), "学分绩 GPA 折算办法"),
    (("体锻", "长跑", "体测免考", "免体测"), "体质健康测试 南湖跑 免测 申请"),
]


def _expand_campus_synonyms(query: str) -> str:
    extras: list[str] = []
    for triggers, expansion in _CAMPUS_SYNONYMS:
        if any(t in query for t in triggers):
            extras.append(expansion)
    if not extras:
        return query
    return f"{query} {' '.join(extras)}"


@dataclass(slots=True)
class _CandidateChunk:
    doc_title: str
    page_or_sec: str
    text: str
    source_type: Literal["PUBLIC", "PRIVATE"]
    title_bigrams: set[str]
    title_alnum: set[str]
    full_bigrams: set[str]
    full_alnum: set[str]
    source_url: str | None
    source_file: str | None
    document_id: str | None


def _extract_cjk_bigrams(text: str, strip_fillers: bool = False) -> set[str]:
    cleaned = _QUERY_FILLER_RE.sub(" ", text) if strip_fillers else text
    bigrams: set[str] = set()
    for run in _CJK_RUN_RE.findall(cleaned):
        if len(run) < 2:
            continue
        for idx in range(len(run) - 1):
            bigrams.add(run[idx : idx + 2])
    return bigrams


def _extract_alnum_tokens(text: str) -> set[str]:
    return set(_ALNUM_TOKEN_RE.findall(text.lower()))


def extract_document_text(file_path: Path) -> str:
    """从 PDF 或纯文本/Markdown 文档中提取纯文本内容。"""
    if not file_path.is_file():
        return ""

    if file_path.suffix.lower() == ".pdf":
        try:
            reader = PdfReader(str(file_path))
            pages: list[str] = []
            for page in reader.pages:
                page_text = _CONTROL_CHAR_RE.sub("", page.extract_text() or "").strip()
                if page_text:
                    pages.append(page_text)
            return "\n".join(pages)
        except Exception:
            return ""

    try:
        raw = file_path.read_bytes()
    except OSError:
        return ""
    if not raw:
        return ""

    for encoding in ("utf-8-sig", "utf-8", "gb18030", "gbk"):
        try:
            text = raw.decode(encoding)
            return _CONTROL_CHAR_RE.sub("", text)
        except UnicodeDecodeError:
            continue
    return _CONTROL_CHAR_RE.sub("", raw.decode("utf-8", errors="ignore"))


def _read_document_text(file_path: str) -> str:
    return extract_document_text(Path(file_path))


def _chunk_text(text: str, chunk_size: int = 400, overlap: int = 40) -> list[str]:
    normalized = re.sub(r"\r\n?", "\n", text).strip()
    if not normalized:
        return []

    paragraphs = [p.strip() for p in re.split(r"\n{2,}", normalized) if p.strip()]
    chunks: list[str] = []
    buffer = ""
    step = max(1, chunk_size - overlap)

    for para in paragraphs:
        if len(para) > chunk_size:
            if buffer:
                chunks.append(buffer)
                buffer = ""
            for start in range(0, len(para), step):
                part = para[start : start + chunk_size].strip()
                if part:
                    chunks.append(part)
                if start + chunk_size >= len(para):
                    break
            continue

        candidate = f"{buffer}\n{para}" if buffer else para
        if len(candidate) <= chunk_size:
            buffer = candidate
        else:
            if buffer:
                chunks.append(buffer)
            buffer = para

    if buffer:
        chunks.append(buffer)
    return chunks


def _build_candidate(
    doc_title: str,
    page_or_sec: str,
    text: str,
    source_type: Literal["PUBLIC", "PRIVATE"],
    source_url: str | None = None,
    source_file: str | None = None,
    document_id: str | None = None,
) -> _CandidateChunk:
    header = f"{doc_title} {page_or_sec}"
    combined = f"{header} {text}"
    return _CandidateChunk(
        doc_title=doc_title,
        page_or_sec=page_or_sec,
        text=text,
        source_type=source_type,
        title_bigrams=_extract_cjk_bigrams(header),
        title_alnum=_extract_alnum_tokens(header),
        full_bigrams=_extract_cjk_bigrams(combined),
        full_alnum=_extract_alnum_tokens(combined),
        source_url=source_url,
        source_file=source_file,
        document_id=document_id,
    )


def _compute_token_weights(
    tokens: set[str],
    doc_freqs: dict[str, int],
    total_docs: int,
    base_weight: float,
) -> dict[str, float]:
    if total_docs < 3:
        return {tok: base_weight for tok in tokens}

    weights: dict[str, float] = {}
    for tok in tokens:
        df = doc_freqs.get(tok, 0)
        if total_docs >= 4 and (df / total_docs) >= 0.75:
            # 校园通用前缀词（如“华中农业大学”）在多数规则中高频出现，需降权避免无关查询误触发
            weights[tok] = base_weight * 0.15
        else:
            idf = math.log((total_docs + 1) / (df + 1)) / math.log(total_docs + 1)
            weights[tok] = base_weight * (0.75 + 0.25 * idf)
    return weights


def _score_candidate(
    cand: _CandidateChunk,
    q_bigrams: set[str],
    q_alnum: set[str],
    bigram_weights: dict[str, float],
    alnum_weights: dict[str, float],
) -> float:
    total_weight = sum(bigram_weights.values()) + sum(alnum_weights.values())
    if total_weight <= 0.0:
        return 0.0

    matched_bigrams = q_bigrams & cand.full_bigrams
    matched_alnum = q_alnum & cand.full_alnum
    matched_weight = sum(bigram_weights[t] for t in matched_bigrams) + sum(
        alnum_weights[t] for t in matched_alnum
    )
    if matched_weight <= 0.0:
        return 0.0

    base_score = matched_weight / total_weight

    title_matched_weight = sum(
        bigram_weights[t] for t in (q_bigrams & cand.title_bigrams)
    ) + sum(alnum_weights[t] for t in (q_alnum & cand.title_alnum))
    title_bonus = 0.08 * (title_matched_weight / total_weight)

    return min(1.0, max(0.0, base_score + title_bonus))


def _format_snippet(text: str, max_chars: int = 360) -> str:
    collapsed = re.sub(r"\s+", " ", text).strip()
    if len(collapsed) <= max_chars:
        return collapsed
    return collapsed[: max_chars - 3].rstrip() + "..."


def _load_public_kb_entries() -> list[dict[str, str]]:
    """从 backend/public_kb/*.md|*.txt 目录自动加载公共校规语料，目录为空时回退内置规则。"""
    if not PUBLIC_KB_DIR.is_dir():
        return list(PUBLIC_HZAU_RULES)

    entries: list[dict[str, str]] = []
    for path in sorted(PUBLIC_KB_DIR.iterdir()):
        if not path.is_file() or path.suffix.lower() not in (".md", ".txt"):
            continue
        raw = extract_document_text(path).strip()
        if not raw:
            continue
        doc_title = path.stem
        current_sec = "正文"
        buf: list[str] = []

        def _flush() -> None:
            body = "\n".join(buf).strip()
            if body:
                source = re.match(r"^原文：\[([^\]]+)\]\((https://[^\s)]+)\)\s*\n", body)
                entry = {
                    "doc_title": source[1] if source else doc_title,
                    "page_or_sec": current_sec,
                    "text": body[source.end():] if source else body,
                    "source_file": path.name,
                }
                if source:
                    entry["source_url"] = source[2]
                entries.append(entry)

        for line in raw.splitlines():
            stripped = line.strip()
            if stripped.startswith("# ") and not stripped.startswith("## "):
                doc_title = stripped[2:].strip() or doc_title
            elif stripped.startswith("## "):
                _flush()
                buf = []
                current_sec = stripped[3:].strip() or "章节"
            else:
                buf.append(line)
        _flush()

    return entries if entries else list(PUBLIC_HZAU_RULES)


def search_dual_layer_kb(
    user_id: int,
    query: str,
    db: Session,
    include_private: bool = True,
    top_k: int = 4,
    min_score: float = 0.30,
) -> dict[str, Any]:
    """在公共校规层与当前用户私有文档层执行双层检索并返回引用溯源。"""
    clean_query = (query or "").strip()
    if not clean_query or top_k <= 0:
        return {"low_confidence": True, "citations": []}

    expanded_query = _expand_campus_synonyms(clean_query)
    q_bigrams = _extract_cjk_bigrams(expanded_query, strip_fillers=True)
    if not q_bigrams:
        q_bigrams = _extract_cjk_bigrams(expanded_query, strip_fillers=False)
    q_alnum = _extract_alnum_tokens(expanded_query)

    if not q_bigrams and not q_alnum:
        return {"low_confidence": True, "citations": []}

    public_entries = _load_public_kb_entries()
    candidates: list[_CandidateChunk] = [
        _build_candidate(
            doc_title=rule["doc_title"],
            page_or_sec=rule["page_or_sec"],
            text=rule["text"],
            source_type="PUBLIC",
            source_url=rule.get("source_url"),
            source_file=rule.get("source_file"),
        )
        for rule in public_entries
    ]

    if include_private and user_id is not None:
        docs = (
            db.query(KBDocument)
            .filter(
                KBDocument.user_id == user_id,
                KBDocument.status == "READY",
            )
            .order_by(KBDocument.created_at.desc())
            .all()
        )
        for doc in docs:
            content = extract_document_text(Path(doc.file_path))
            if not content.strip():
                continue
            chunks = _chunk_text(content, chunk_size=400, overlap=40)
            for idx, chunk in enumerate(chunks, start=1):
                candidates.append(
                    _build_candidate(
                        doc_title=doc.doc_name,
                        page_or_sec=f"片段 {idx}",
                        text=chunk,
                        source_type="PRIVATE",
                        document_id=doc.doc_id,
                    )
                )

    total_docs = len(candidates)
    bigram_df: dict[str, int] = {
        bg: sum(1 for c in candidates if bg in c.full_bigrams) for bg in q_bigrams
    }
    alnum_df: dict[str, int] = {
        tok: sum(1 for c in candidates if tok in c.full_alnum) for tok in q_alnum
    }

    bigram_weights = _compute_token_weights(q_bigrams, bigram_df, total_docs, base_weight=1.0)
    alnum_weights = _compute_token_weights(q_alnum, alnum_df, total_docs, base_weight=2.0)

    scored: list[tuple[float, _CandidateChunk]] = []
    for cand in candidates:
        score = _score_candidate(cand, q_bigrams, q_alnum, bigram_weights, alnum_weights)
        if score >= min_score:
            scored.append((score, cand))

    scored.sort(key=lambda pair: (pair[0], pair[1].source_type == "PRIVATE"), reverse=True)
    matched = scored[:top_k]

    return {
        "low_confidence": len(matched) == 0,
        "citations": [
            {
                "doc_title": cand.doc_title,
                "page_or_sec": cand.page_or_sec,
                "score": round(score, 3),
                "snippet": _format_snippet(cand.text),
                "source_type": cand.source_type,
                "source_kind": "PRIVATE" if cand.document_id else "OFFICIAL" if cand.source_url else "PROJECT",
                "source_url": cand.source_url,
                "source_file": cand.source_file,
                "document_id": cand.document_id,
            }
            for score, cand in matched
        ],
    }
