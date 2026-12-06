from __future__ import annotations

from abc import ABC, abstractmethod

from app.schemas.dto import CampusRunSummaryResponse
from app.services.hzau.mock_data import get_mock_campus_run_summary


class ICampusRunProvider(ABC):
    """校园跑数据提供方抽象接口，便于后续平滑接入官方/授权数据源。"""

    @abstractmethod
    async def fetch_summary(self, student_no: str, semester: str = "2026-2027-1") -> CampusRunSummaryResponse:
        raise NotImplementedError


class MockCampusRunProvider(ICampusRunProvider):
    """默认本地快照实现，供黑客松演示、开发联调及无授权数据源时降级使用。"""

    async def fetch_summary(self, student_no: str, semester: str = "2026-2027-1") -> CampusRunSummaryResponse:
        return get_mock_campus_run_summary(semester=semester)


campus_run_provider: ICampusRunProvider = MockCampusRunProvider()
