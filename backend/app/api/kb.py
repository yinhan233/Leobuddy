from __future__ import annotations

import hashlib
import uuid
from pathlib import Path
from typing import Any

from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from sqlalchemy.orm import Session

from app.core.config import UPLOAD_DIR
from app.core.security import get_current_user
from app.db.database import get_db
from app.db.models import KBDocument, User
from app.services.kb_search import PUBLIC_KB_DIR, extract_document_text, search_dual_layer_kb

router = APIRouter(prefix="/api/kb", tags=["Knowledge Base"])

ALLOWED_DOC_EXTS = {".pdf", ".md", ".txt"}
MAX_DOC_BYTES = 20 * 1024 * 1024


@router.post("/upload")
async def upload_kb_document(
    file: UploadFile = File(...),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    filename = Path(file.filename or "document.txt").name
    ext = Path(filename).suffix.lower()
    if ext not in ALLOWED_DOC_EXTS:
        raise HTTPException(status_code=400, detail="仅支持 PDF、MD、TXT 文档格式")

    content = await file.read()
    if len(content) > MAX_DOC_BYTES:
        raise HTTPException(status_code=400, detail="仅支持 20MB 以内的文档")
    if not content:
        raise HTTPException(status_code=400, detail="上传文件不能为空")

    file_hash = hashlib.sha256(content).hexdigest()
    existing = (
        db.query(KBDocument)
        .filter(
            KBDocument.user_id == user.user_id,
            KBDocument.file_hash == file_hash,
        )
        .first()
    )
    if existing is not None:
        return {
            "doc_id": existing.doc_id,
            "doc_name": existing.doc_name,
            "chunk_count": existing.chunk_count,
            "status": existing.status,
            "duplicate": True,
        }

    doc_id = str(uuid.uuid4())
    user_dir = UPLOAD_DIR / f"user_{user.user_id}"
    user_dir.mkdir(parents=True, exist_ok=True)
    save_path = user_dir / f"{doc_id}{ext}"
    save_path.write_bytes(content)

    extracted = extract_document_text(save_path)
    stripped_text = extracted.strip()
    if ext == ".pdf" and len(stripped_text) < 10:
        doc = KBDocument(
            doc_id=doc_id,
            user_id=user.user_id,
            doc_name=filename,
            file_path=str(save_path),
            file_hash=file_hash,
            chunk_count=0,
            status="LIMITED",
        )
        db.add(doc)
        db.commit()
        return {
            "doc_id": doc.doc_id,
            "doc_name": doc.doc_name,
            "chunk_count": 0,
            "status": "LIMITED",
            "duplicate": False,
            "message": "解析受限：未检测到可提取文字层，请上传文字版文档或直接使用图片问答",
        }

    chunk_count = max(1, (len(stripped_text) + 399) // 400)
    doc = KBDocument(
        doc_id=doc_id,
        user_id=user.user_id,
        doc_name=filename,
        file_path=str(save_path),
        file_hash=file_hash,
        chunk_count=chunk_count,
        status="READY",
    )
    db.add(doc)
    db.commit()
    return {
        "doc_id": doc.doc_id,
        "doc_name": doc.doc_name,
        "chunk_count": doc.chunk_count,
        "status": "READY",
        "duplicate": False,
    }


@router.get("/documents")
def list_kb_documents(
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    docs = (
        db.query(KBDocument)
        .filter(KBDocument.user_id == user.user_id)
        .order_by(KBDocument.created_at.desc())
        .all()
    )
    return {
        "documents": [
            {
                "doc_id": d.doc_id,
                "doc_name": d.doc_name,
                "chunk_count": d.chunk_count,
                "status": d.status,
                "created_at": d.created_at.isoformat(),
            }
            for d in docs
        ]
    }


@router.get("/search")
def search_kb(
    query: str = Query(..., min_length=1),
    include_private: bool = Query(default=True),
    top_k: int = Query(default=4, ge=1, le=10),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return search_dual_layer_kb(
        user_id=user.user_id,
        query=query,
        db=db,
        include_private=include_private,
        top_k=top_k,
    )


@router.get("/public-documents/{filename}")
def get_public_document(filename: str) -> dict[str, str]:
    path = PUBLIC_KB_DIR / Path(filename).name
    if filename != path.name or path.suffix.lower() not in {".md", ".txt"} or not path.is_file():
        raise HTTPException(status_code=404, detail="资料不存在。")
    return {"name": path.name, "text": extract_document_text(path)}


@router.get("/documents/{doc_id}/text")
def get_private_document(
    doc_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, str]:
    doc = db.query(KBDocument).filter(KBDocument.doc_id == doc_id, KBDocument.user_id == user.user_id).first()
    if doc is None or not Path(doc.file_path).is_file():
        raise HTTPException(status_code=404, detail="资料不存在或已删除。")
    return {"name": doc.doc_name, "text": extract_document_text(Path(doc.file_path))}


@router.delete("/documents/{doc_id}")
def delete_kb_document(
    doc_id: str,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    doc = (
        db.query(KBDocument)
        .filter(KBDocument.doc_id == doc_id, KBDocument.user_id == user.user_id)
        .first()
    )
    if not doc:
        raise HTTPException(status_code=404, detail="私有知识文档不存在")
    file_path = Path(doc.file_path)
    db.delete(doc)
    db.commit()
    try:
        if file_path.exists():
            file_path.unlink()
    except OSError:
        pass
    return {"deleted": True, "doc_id": doc_id}
