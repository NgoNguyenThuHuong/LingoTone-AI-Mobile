# Password Hashing Security Architecture V2 (Issue #29)

> **Thuật toán chính thức:** Argon2id (`cryptography: 2.9.0`, OWASP primary recommendation)
> **Tương thích ngược:** Legacy `pbkdf2_sha256$<iter>$<salt>$<hash>` với lazy rehash an toàn

---

## 1. Algorithm Selection & OWASP Rationale

- **Lựa chọn:** **Argon2id** (`m = 19456` KiB / 19 MiB, `t = 2`, `p = 1`, `salt = 16` bytes, `hash = 32` bytes).
- **Tham chiếu OWASP Password Storage Cheat Sheet:** Khuyến nghị hàng đầu cho Argon2id là `m=19 MiB, t=2, p=1` (memory-hard, kháng GPU/ASIC).
- **So sánh benchmark thực tế (Windows 11 Pro, 8 cores, Dart VM):**
  - `Argon2id (m=19456, t=2, p=1)`: `p50 = 148 ms`, `p95 = 172 ms` (`verify`: `p50 = 152 ms`, `p95 = 211 ms`).
  - `PBKDF2-HMAC-SHA256 (600,000 iterations)`: `4,724 ms` (~11.5x–30x chậm hơn và không có memory-hardness).

---

## 2. Versioned Hash Format (PHC)

```text
$argon2id$v=19$m=19456,t=2,p=1$<salt_b64_nopad>$<hash_b64_nopad>
```

- **Giới hạn parse an toàn (chống DoS từ metadata giả mạo):**
  - `v == 19`, `1024 <= m <= 65536`, `1 <= t <= 10`, `1 <= p <= 4`, `16 <= salt <= 64` bytes, `16 <= hash <= 64` bytes.
  - Legacy `pbkdf2_sha256`: `1000 <= iter <= 1000000`, `16 <= salt <= 64` bytes, `16 <= hash <= 64` bytes.
- Lưu trong cột `users.password_hash` (`TEXT`), tương thích cả PostgreSQL 16 (Local/CI) và PostgreSQL 17.12 (Supabase Cloud) không cần schema migration.

---

## 3. Backward Compatibility & Lazy Rehash

- `PasswordHasher.verify()` xác minh cả `$argon2id$...` lẫn `pbkdf2_sha256$...` bằng constant-time comparison (`_constantTimeEquals`).
- Khi user đăng nhập thành công (`AuthService.login`):
  - Nếu `needsRehash(storedHash)` trả `true` (legacy PBKDF2 hoặc Argon2id yếu hơn cấu hình hiện tại), Backend hash lại bằng Argon2id và gọi `AuthRepository.upgradePasswordHashIfUnchanged(userId, expectedOldHash, newHash)`.
  - Câu lệnh SQL `UPDATE users SET password_hash = @newHash, updated_at = NOW() WHERE id = @userId::uuid AND password_hash = @oldHash` chống race condition khi login đồng thời hoặc đổi mật khẩu song song.
  - Đăng nhập sai mật khẩu **không bao giờ** kích hoạt rehash; tài khoản Google-only (`password_hash IS NULL`) không bị ảnh hưởng.

---

## 4. Worker Isolate & Concurrency Protection

- Mỗi tác vụ `hash()` / `verify()` được offload sang worker isolate qua `Isolate.run(...)` để **không block HTTP event loop của Shelf**.
- **Bounded Concurrency & Queue:**
  - `maxConcurrentJobs = 4`, `maxQueueSize = 16`, `jobTimeout = 15s`.
  - Vượt ngưỡng `active + queued` → trả ngay `503 HASH_QUEUE_OVERLOAD` (fail fast).
- **Lưu ý giới hạn:** Bounded hashing giảm rủi ro CPU/memory exhaustion trên một node, **không thay thế** Distributed Rate Limiting (Issue `#30`).

---

## 5. Troubleshooting

- `503 HASH_QUEUE_OVERLOAD`: Hệ thống đang xử lý tối đa số job hashing đồng thời; client thử lại sau ít giây.
- `401 Invalid email or password`: Kiểm tra mật khẩu hoặc tài khoản thuộc `auth_provider = 'google'` (chưa có mật khẩu local).
