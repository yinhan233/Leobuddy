"""Leobuddy 校园生活接口客户端包。"""

from .cas import CasAuthError, CasSession
from .client import ApiError, ApiResponse, CampusClient, MfaRequiredError
from .crypto import PUBLIC_KEY_PEM, encrypt_cas_password, encrypt_password, rsa_encrypt_b64
from .mcp_server import CampusMcpApp, serve_stdio
from .payments import (
    CampusPaymentService,
    PaymentChannel,
    PaymentEntry,
    extract_payment_links,
)
from .portal_services import (
    CampusPublicServices,
    PortalServicesClient,
    VenueClient,
    parse_html_tables,
)

__all__ = [
    "ApiError",
    "ApiResponse",
    "CampusClient",
    "CampusMcpApp",
    "CampusPaymentService",
    "CampusPublicServices",
    "CasAuthError",
    "CasSession",
    "MfaRequiredError",
    "PUBLIC_KEY_PEM",
    "PaymentChannel",
    "PaymentEntry",
    "PortalServicesClient",
    "VenueClient",
    "encrypt_cas_password",
    "encrypt_password",
    "extract_payment_links",
    "parse_html_tables",
    "rsa_encrypt_b64",
    "serve_stdio",
]
