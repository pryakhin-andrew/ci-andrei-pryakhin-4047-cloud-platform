import re
import secrets
import string
from pathlib import Path

import pytest

from app.security import check_password

TFVARS = Path(__file__).resolve().parents[1] / "infra" / "terraform.tfvars"


def tfvar(name: str) -> str:
    match = re.search(rf"^{name}\s*=\s*\"?([^\"\n#]+)\"?", TFVARS.read_text(), re.MULTILINE)
    assert match, f"{name} is missing in {TFVARS}"
    return match.group(1).strip()


MIN_LENGTH = int(tfvar("password_min_length"))
REQUIRE_SYMBOL = tfvar("password_require_symbol") == "true"
GENERATED_LENGTH = int(tfvar("generated_password_length"))


def generate_like_terraform() -> str:
    alphabet = string.ascii_letters + string.digits
    while True:
        pw = "".join(secrets.choice(alphabet) for _ in range(GENERATED_LENGTH))
        if (
            sum(c.isupper() for c in pw) >= 2
            and sum(c.islower() for c in pw) >= 2
            and sum(c.isdigit() for c in pw) >= 2
        ):
            return pw


def test_generated_passwords_satisfy_variant_policy():
    for _ in range(500):
        result = check_password(generate_like_terraform(), MIN_LENGTH, REQUIRE_SYMBOL)
        assert result["ok"], result


@pytest.mark.parametrize(
    "weak",
    ["password", "Rehearsal1", "Abcdefghij12", "rehearsalroom2026", "REHEARSALROOM2026", "RehearsalRoomAB"],
)
def test_weak_passwords_are_rejected(weak):
    assert check_password(weak, MIN_LENGTH, REQUIRE_SYMBOL)["ok"] is False


def test_strong_password_without_symbol_is_accepted():
    assert check_password("Rehearsal2026Room", MIN_LENGTH, REQUIRE_SYMBOL)["ok"] is True
