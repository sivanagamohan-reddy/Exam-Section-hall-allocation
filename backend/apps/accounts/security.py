from django.core.cache import cache

MAX_ATTEMPTS = 5
LOCK_SECONDS = 15 * 60


def _key(username: str, ip_address: str) -> str:
    return f'login_attempt:{username.lower()}:{ip_address}'


def register_failure(username: str, ip_address: str) -> int:
    key = _key(username, ip_address)
    attempts = cache.get(key, 0) + 1
    cache.set(key, attempts, LOCK_SECONDS)
    return attempts


def clear_failures(username: str, ip_address: str) -> None:
    cache.delete(_key(username, ip_address))


def is_locked(username: str, ip_address: str) -> bool:
    return cache.get(_key(username, ip_address), 0) >= MAX_ATTEMPTS
