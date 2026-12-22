# Team Onboarding Guide — LingoTone AI Mobile

Tài liệu chào mừng và hướng dẫn cấu hình cho **4 thành viên** nhóm LingoTone AI Mobile.

---

## 1. Danh sách thành viên & Trạng thái GitHub

| Thành viên | GitHub Username | Vai trò | Issues phụ trách |
|---|---|---|---|
| Ngô Nguyễn Thu Hương | `NgoNguyenThuHuong` | Leader, Core Developer | `#2–#7` (`ISS-01..ISS-06`) |
| Nguyễn Trường Phát | `Nguyen-Truong-Phat` | Core Developer (AI/Data Cache/Practice) | `#8–#13` (`ISS-07..ISS-12`) |
| Đặng Thị Bích Hợp | `bichhop05` | Flutter Developer (UI Core) | `#14–#19` (`ISS-13..ISS-18`) |
| Ngô Cẩm Nhung | `NgoCamNhung` | Flutter Developer (UI Features) | `#20–#25` (`ISS-19..ISS-24`) |

> **Lưu ý quan trọng:** Thành viên `NgoCamNhung` cần chấp nhận lời mời collaborator trên GitHub (`NgoNguyenThuHuong/LingoTone-AI-Mobile`) trước khi push nhánh hoặc nhận assign trực tiếp trên Issue `#20–#25`.

---

## 2. API Keys & Secrets Onboarding

| Secret / Biến môi trường | Ai cần? | Lưu ở đâu? | Ghi chú bảo mật |
|---|---|---|---|
| `PGUSER`, `PGPASSWORD`, `PGDATABASE` | Cả nhóm (khi chạy Backend local) | `database/.env` & `backend/.env` | Dùng mật khẩu local riêng của bạn; **không commit `.env`**. |
| `JWT_SECRET` | Cả nhóm (khi chạy Backend local) | `backend/.env` | Tự tạo chuỗi ngẫu nhiên >= 32 ký tự local; không dùng secret production. |
| `GOOGLE_CLIENT_ID` | Khi test Google OAuth | `backend/.env` | Liên hệ Leader để lấy Web Client ID test hoặc dùng tài khoản đăng ký `/api/v1/auth/register`. |
| `GEMINI_API_KEY` | **Phát** (khi làm `ISS-07`+) | `backend/.env` (**chỉ Backend**) | **TUYỆT ĐỐI KHÔNG** đưa Gemini API Key vào code Flutter (`lib/`). Hợp và Nhung **không bắt buộc** phải có `GEMINI_API_KEY` khi làm UI. |

---

## 3. Tài liệu đọc bắt buộc theo vai trò

- **Tất cả thành viên:**
  - [ENVIRONMENT_SETUP.md](ENVIRONMENT_SETUP.md)
  - [TEAM_WORKFLOW.md](TEAM_WORKFLOW.md)
  - [TEAM_FILE_OWNERSHIP.md](TEAM_FILE_OWNERSHIP.md)
  - [FLUTTER_ARCHITECTURE_GUIDE.md](../mobile/FLUTTER_ARCHITECTURE_GUIDE.md)
  - [API_INTEGRATION_GUIDE.md](../api/API_INTEGRATION_GUIDE.md)
- **Checklist sẵn sàng:** Chạy [TEAM_ONBOARDING_MASTER_PROMPT.md](TEAM_ONBOARDING_MASTER_PROMPT.md) và điền báo cáo theo [TEAM_ENVIRONMENT_REPORT_TEMPLATE.md](TEAM_ENVIRONMENT_REPORT_TEMPLATE.md) gửi Leader nghiệm thu trước khi code Issue đầu tiên.
