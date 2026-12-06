"""密码加密工具模块（与客户端及 CAS 的 RSA/ECB/PKCS1Padding 规则一致）。"""

from __future__ import annotations

import base64
import secrets

PUBLIC_KEY_PEM = """-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQC4juOc5iyP+n1xZCtEtT4lZNeZ
9UsFMla+t/+wIEx62Kwej7fiMZq04XfeS9yJQ1yTIT+08xezGGOo06H9OeKXy4et
WZ/tRqrSp8Qv/IOJO+RxgcarrZqdSKZaoygscePqWaZzWv0z26vkY43z5tdm7MSC
CAwbgL5zteyGGD5gmQIDAQAB
-----END PUBLIC KEY-----"""


def _read_asn1_tlv(data: bytes, offset: int) -> tuple[int, bytes, int]:
    """读取一个 DER 编码的 ASN.1 TLV 节点，返回 (tag, value_bytes, next_offset)。"""
    tag = data[offset]
    offset += 1
    length_byte = data[offset]
    offset += 1
    if length_byte < 0x80:
        length = length_byte
    else:
        num_octets = length_byte & 0x7F
        length = int.from_bytes(data[offset : offset + num_octets], "big")
        offset += num_octets
    value = data[offset : offset + length]
    return tag, value, offset + length


def parse_rsa_public_key_pem(pem: str = PUBLIC_KEY_PEM) -> tuple[int, int]:
    """解析 X.509 SubjectPublicKeyInfo 格式 PEM 公钥，返回 (n, e)。"""
    lines = [
        line.strip()
        for line in pem.splitlines()
        if line.strip() and not line.strip().startswith("-----")
    ]
    der = base64.b64decode("".join(lines))

    tag, spki_body, _ = _read_asn1_tlv(der, 0)
    if tag != 0x30:
        raise ValueError("无效的 SubjectPublicKeyInfo 结构")

    _, _, pos = _read_asn1_tlv(spki_body, 0)
    bit_tag, bit_string, _ = _read_asn1_tlv(spki_body, pos)
    if bit_tag != 0x03 or not bit_string:
        raise ValueError("无效的 subjectPublicKey BIT STRING")

    rsa_der = bit_string[1:]
    rsa_tag, rsa_seq, _ = _read_asn1_tlv(rsa_der, 0)
    if rsa_tag != 0x30:
        raise ValueError("无效的 RSAPublicKey 结构")

    n_tag, n_bytes, pos2 = _read_asn1_tlv(rsa_seq, 0)
    e_tag, e_bytes, _ = _read_asn1_tlv(rsa_seq, pos2)
    if n_tag != 0x02 or e_tag != 0x02:
        raise ValueError("无效的 RSA INTEGER 字段")

    return int.from_bytes(n_bytes, "big"), int.from_bytes(e_bytes, "big")


def rsa_pkcs1_v15_encrypt(plaintext: bytes, n: int, e: int) -> bytes:
    """执行标准 PKCS#1 v1.5 公钥加密。"""
    key_size = (n.bit_length() + 7) // 8
    max_msg_len = key_size - 11
    if len(plaintext) > max_msg_len:
        raise ValueError(f"明文过长，最多支持 {max_msg_len} 字节")

    ps_len = key_size - len(plaintext) - 3
    padding = bytearray()
    while len(padding) < ps_len:
        byte = secrets.randbelow(255) + 1
        padding.append(byte)

    em = b"\x00\x02" + bytes(padding) + b"\x00" + plaintext
    m = int.from_bytes(em, "big")
    c = pow(m, e, n)
    return c.to_bytes(key_size, "big")


def rsa_encrypt_b64(plaintext: str, pem: str = PUBLIC_KEY_PEM) -> str:
    """使用指定 PEM 公钥加密并返回纯 Base64 字符串。"""
    n, e = parse_rsa_public_key_pem(pem)
    cipher_bytes = rsa_pkcs1_v15_encrypt(plaintext.encode("utf-8"), n, e)
    return base64.b64encode(cipher_bytes).decode("ascii")


def encrypt_password(password: str, pem: str = PUBLIC_KEY_PEM) -> str:
    """按应用客户端规范加密密码：Base64(RSA/ECB/PKCS1Padding(utf8)) + '_RSA'。"""
    return f"{rsa_encrypt_b64(password, pem)}_RSA"


def encrypt_cas_password(password: str, pem: str) -> str:
    """按统一身份认证 CAS 规范加密密码：'__RSA__' + Base64(...)。"""
    return f"__RSA__{rsa_encrypt_b64(password, pem)}"
