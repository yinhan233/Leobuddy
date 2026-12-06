from __future__ import annotations

import hashlib
from abc import ABC, abstractmethod
from datetime import datetime

from pydantic import BaseModel, Field


class DormPowerResponse(BaseModel):
    """华农学生寝室电费余量查询响应模型。"""

    source: str
    building: str
    floor: str
    room: str
    remaining_kwh: float
    estimated_days: int
    reading_time: str
    low_power_warning: bool


class IDormPowerProvider(ABC):
    """寝室电费数据源抽象接口，支持后续无缝接入水电充值平台或校园卡中心接口。"""

    @abstractmethod
    async def fetch_power(self, building: str, floor: str, room: str) -> DormPowerResponse:
        raise NotImplementedError


class MockDormPowerProvider(IDormPowerProvider):
    """默认本地寝室电费快照实现，供开发联调与演示降级使用。"""

    async def fetch_power(self, building: str, floor: str, room: str) -> DormPowerResponse:
        key = f"{building}:{floor}:{room}".encode("utf-8")
        digest = int(hashlib.sha256(key).hexdigest()[:6], 16)
        # 生成 12.0 ~ 78.0 kWh 的稳定可复现电量值；尾号 404/000 等也可自然覆盖低电告警场景
        remaining_kwh = round(12.0 + (digest % 660) / 10.0, 1)
        daily_usage = 3.6
        estimated_days = max(1, int(remaining_kwh / daily_usage))
        return DormPowerResponse(
            source="MOCK_DORM_POWER",
            building=building,
            floor=floor,
            room=room,
            remaining_kwh=remaining_kwh,
            estimated_days=estimated_days,
            reading_time=datetime.now().strftime("%Y-%m-%d %H:%M"),
            low_power_warning=remaining_kwh < 20.0,
        )


dorm_power_provider: IDormPowerProvider = MockDormPowerProvider()
_mock_dorm_fallback = MockDormPowerProvider()


async def query_dorm_power(
    building: str = "荟园6栋",
    floor: str = "3层",
    room: str = "312",
    allow_mock: bool = True,
) -> DormPowerResponse:
    """查询华农寝室剩余电量；当尚未接入真实数据源或上游异常时可降级至本地 Mock 快照。"""
    clean_building = building.strip() or "荟园6栋"
    clean_floor = floor.strip() or "3层"
    clean_room = room.strip() or "312"

    is_mock_provider = isinstance(dorm_power_provider, MockDormPowerProvider)
    if is_mock_provider and not allow_mock:
        raise RuntimeError("未配置在线寝室电费数据源，无法执行非 Mock 查询")

    try:
        return await dorm_power_provider.fetch_power(
            building=clean_building,
            floor=clean_floor,
            room=clean_room,
        )
    except Exception:
        if not allow_mock:
            raise
        return await _mock_dorm_fallback.fetch_power(
            building=clean_building,
            floor=clean_floor,
            room=clean_room,
        )


class LibraryBookDTO(BaseModel):
    """华农图书馆馆藏书目条目 DTO。"""

    title: str
    author: str
    publisher: str
    call_no: str
    location: str
    total_copies: int = Field(..., ge=0)
    available_copies: int = Field(..., ge=0)
    isbn: str


class LibrarySearchResponse(BaseModel):
    """华农图书馆馆藏检索响应模型。"""

    source: str
    keyword: str
    page: int = Field(default=1, ge=1)
    total: int = Field(default=0, ge=0)
    books: list[LibraryBookDTO]


class ILibraryProvider(ABC):
    """图书馆 OPAC 检索抽象接口，便于后续平滑接入华农图书馆真实检索服务。"""

    @abstractmethod
    async def search(self, keyword: str, search_type: str = "title", page: int = 1) -> LibrarySearchResponse:
        raise NotImplementedError


MOCK_HZAU_LIBRARY_CATALOG: list[LibraryBookDTO] = [
    LibraryBookDTO(
        title="机器学习",
        author="周志华",
        publisher="清华大学出版社",
        call_no="TP181/Z68",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=8,
        available_copies=3,
        isbn="9787302423287",
    ),
    LibraryBookDTO(
        title="深度学习",
        author="[美] 伊恩·古德费洛 等",
        publisher="人民邮电出版社",
        call_no="TP18/G53",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=6,
        available_copies=2,
        isbn="9787115461476",
    ),
    LibraryBookDTO(
        title="Python编程：从入门到实践（第3版）",
        author="[美] 埃里克·马瑟斯",
        publisher="人民邮电出版社",
        call_no="TP311.56/M16",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=10,
        available_copies=5,
        isbn="9787115613639",
    ),
    LibraryBookDTO(
        title="数据库系统概论（第6版）",
        author="王珊, 杜小勇, 陈红",
        publisher="高等教育出版社",
        call_no="TP311.13/W26",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=12,
        available_copies=4,
        isbn="9787040596489",
    ),
    LibraryBookDTO(
        title="算法导论（原书第4版）",
        author="[美] 托马斯·科尔曼 等",
        publisher="机械工业出版社",
        call_no="TP301.6/C43",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=5,
        available_copies=1,
        isbn="9787111756576",
    ),
    LibraryBookDTO(
        title="深入理解计算机系统（原书第3版）",
        author="[美] 兰德尔·E. 布莱恩特",
        publisher="机械工业出版社",
        call_no="TP303/B73",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=7,
        available_copies=2,
        isbn="9787111544937",
    ),
    LibraryBookDTO(
        title="软件工程导论（第6版）",
        author="张海藩, 牟永敏",
        publisher="清华大学出版社",
        call_no="TP311.5/Z31",
        location="华农图书馆三楼信息技术借阅区",
        total_copies=9,
        available_copies=6,
        isbn="9787302330981",
    ),
    LibraryBookDTO(
        title="现代分子生物学（第5版）",
        author="朱玉贤, 李毅, 郑晓峰, 郭红卫",
        publisher="高等教育出版社",
        call_no="Q7/Z75",
        location="华农图书馆二楼自然科学与生命科学阅览室",
        total_copies=14,
        available_copies=7,
        isbn="9787040513042",
    ),
    LibraryBookDTO(
        title="植物生理学（第8版）",
        author="王小菁",
        publisher="高等教育出版社",
        call_no="Q945/W26",
        location="华农图书馆四楼农业与生命科学借阅区",
        total_copies=16,
        available_copies=9,
        isbn="9787040511628",
    ),
    LibraryBookDTO(
        title="概率论与数理统计（第5版）",
        author="盛骤, 谢式千, 潘承毅",
        publisher="高等教育出版社",
        call_no="O21/S47",
        location="华农图书馆二楼自然科学与生命科学阅览室",
        total_copies=15,
        available_copies=8,
        isbn="9787040543414",
    ),
]


def _book_matches(book: LibraryBookDTO, keyword: str, search_type: str) -> bool:
    kw = keyword.strip().lower()
    if not kw:
        return True
    normalized_type = search_type.strip().lower()
    field_map: dict[str, tuple[str, ...]] = {
        "title": (book.title,),
        "author": (book.author,),
        "isbn": (book.isbn,),
        "call_no": (book.call_no,),
        "publisher": (book.publisher,),
    }
    fields = field_map.get(
        normalized_type,
        (book.title, book.author, book.publisher, book.call_no, book.location, book.isbn),
    )
    return any(kw in f.lower() for f in fields)


class MockLibraryProvider(ILibraryProvider):
    """默认本地华农图书馆馆藏目录快照，支持按题名/作者/ISBN过滤及兜底推荐。"""

    async def search(self, keyword: str, search_type: str = "title", page: int = 1) -> LibrarySearchResponse:
        safe_page = max(1, page)
        page_size = 10
        clean_keyword = keyword.strip()

        matched = [b for b in MOCK_HZAU_LIBRARY_CATALOG if _book_matches(b, clean_keyword, search_type)]
        if not matched:
            # 当精确字段未命中时，放宽至全字段匹配，仍无结果则返回精选馆藏作为参考
            matched = [b for b in MOCK_HZAU_LIBRARY_CATALOG if _book_matches(b, clean_keyword, "all")]
        if not matched:
            matched = MOCK_HZAU_LIBRARY_CATALOG[:5]

        start = (safe_page - 1) * page_size
        end = start + page_size
        return LibrarySearchResponse(
            source="MOCK_HZAU_LIBRARY",
            keyword=clean_keyword,
            page=safe_page,
            total=len(matched),
            books=matched[start:end],
        )


library_provider: ILibraryProvider = MockLibraryProvider()
_mock_library_fallback = MockLibraryProvider()


async def search_library(
    keyword: str,
    search_type: str = "title",
    page: int = 1,
    allow_mock: bool = True,
) -> LibrarySearchResponse:
    """检索华农图书馆馆藏书目；未配置在线 OPAC 数据源或上游异常时可降级至本地馆藏快照。"""
    is_mock_provider = isinstance(library_provider, MockLibraryProvider)
    if is_mock_provider and not allow_mock:
        raise RuntimeError("未配置在线图书馆 OPAC 数据源，无法执行非 Mock 检索")

    try:
        return await library_provider.search(keyword=keyword, search_type=search_type, page=page)
    except Exception:
        if not allow_mock:
            raise
        return await _mock_library_fallback.search(keyword=keyword, search_type=search_type, page=page)
