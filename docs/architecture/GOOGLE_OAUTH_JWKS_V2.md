# Google OAuth RS256/JWKS Architecture (Issue #28)

> **Trạng thái:** Đã triển khai & nghiệm thu thực tế trên Local Docker PostgreSQL và Supabase Cloud (Phase V2.3.1).

---

## 1. Phân biệt Google ID Token (RS256) vs Custom JWT của LingoTone

- **Google ID Token (Inbound từ Android `google_sign_in`):** Ký bởi Google bằng **RS256** (asymmetric RSA-2048), xác minh cục bộ trên Dart Shelf thông qua Google JWKS (`https://www.googleapis.com/oauth2/v3/certs`).
- **LingoTone Access Token (Outbound từ Dart Shelf):** Ký bởi Dart Shelf (`JwtService`) bằng `JWT_SECRET` (HS256, không thay đổi trong phạm vi Issue #28) + Refresh Token rotation lưu SHA-256 hash trong `refresh_tokens`.

---

## 2. Cơ chế xác minh RS256/JWKS (`JwksGoogleTokenVerifier`)

1. **Header validation:** Chỉ chấp nhận `alg == 'RS256'`, `typ == null || typ == 'JWT'`, và `kid` không rỗng. Từ chối `alg=none`, `HS256`, hoặc thiếu `kid` (`401 INVALID_GOOGLE_TOKEN`).
2. **Trusted JWKS source:** Chỉ tải từ `https://www.googleapis.com/oauth2/v3/certs` (không bao giờ dùng `jku`/`x5u` từ JWT header và **không fallback sang `tokeninfo`**).
3. **Cryptographic verification:** Dùng `JWTKey.fromJWK(jwk)` + `JWT.verify(idToken, key)` (`dart_jsonwebtoken`) xác minh chữ ký RS256 trước khi đọc payload.
4. **Claims validation (với clock skew `60s`):**
   - `iss`: `'accounts.google.com'` hoặc `'https://accounts.google.com'`
   - `aud`: Thuộc allowlist `GOOGLE_CLIENT_ID`
   - `azp`: Kiểm tra khi multi-audience hoặc khi cấu hình `allowedAzpClientIds`
   - `exp`, `nbf`, `iat`: Trong giới hạn thời gian hợp lệ
   - `sub`, `email`, `email_verified == true`
   - `nonce`: Kiểm tra nếu `expectedNonce` được truyền vào

---

## 3. JWKS Cache, Key Rotation & Error Handling

- **In-memory cache:** Tuân thủ `Cache-Control: max-age` trong khoảng `1 phút` – `24 giờ` (mặc định `5 phút`).
- **Single-flight refresh:** Các request đồng thời dùng chung một HTTP call (`10s` timeout).
- **Key rotation & Anti-flooding:** Khi gặp `kid` chưa có trong cache, chỉ refresh nếu lần fetch trước cách hiện tại >= `30s`; nếu trong cửa sổ chống flooding → fail closed `401`.
- **Failure handling:** Mất mạng / timeout / JWKS lỗi → `503 GOOGLE_VERIFICATION_UNAVAILABLE`; không dùng cache hết hạn vô thời hạn.
- **Account Linking:** Dùng `google_sub` làm định danh ổn định; nếu email đã thuộc tài khoản `local` có mật khẩu → trả `409 EMAIL_COLLISION` (không tự động gộp tài khoản).

---

## 4. Troubleshooting

- `503 GOOGLE_OAUTH_NOT_CONFIGURED`: Kiểm tra `GOOGLE_CLIENT_ID` trong `backend/.env` hoặc `backend/.env.cloud.runtime` khớp `GOOGLE_WEB_CLIENT_ID` của Flutter (`824040835000-3j48pcc70sn9toqo2js1fs31ctsm1nft.apps.googleusercontent.com`).
- `401 INVALID_GOOGLE_CLAIMS`: Kiểm tra đồng hồ hệ thống, `aud`, `iss`, và `email_verified`.
