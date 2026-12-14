# Team Git Workflow (NO PULL REQUEST FOR DEVELOP)

Từ Phase 1.4 trở đi, nhóm áp dụng **quy trình tích hợp trực tiếp vào `develop` (NO PR)** theo Ruleset `Protect develop`.

> **Cấm tuyệt đối:** Không tạo PR vào `develop`, không `git push --force`, không push trực tiếp vào `main`, không admin bypass Ruleset, không gỡ Required Status Checks (`Flutter Android CI`, `Backend Dart CI`).

---

## 1. Quy trình 16 bước cho mỗi Issue

1. **Clone / mở repository** và kiểm tra `git status` sạch.
2. **Chuyển sang `develop`:** `git switch develop`
3. **Đồng bộ `develop` mới nhất:** `git pull --ff-only origin develop`
4. **Tạo feature branch** từ `develop` theo tên trong Issue (ví dụ `feat/iss-13-login-register-ui`).
5. **Triển khai đúng phạm vi Issue**, giữ code sạch, đúng architecture & UTF-8.
6. **Chạy kiểm thử local đầy đủ:** `powershell -ExecutionPolicy Bypass -File .\scripts\verify-project.ps1` (Flutter analyze, tests, APK + Backend tests đều PASS).
7. **Commit** với Conventional Commits và `Refs #<so-issue>`.
8. **Push feature branch:** `git push -u origin <ten-nhanh>`
9. **Chờ cả 2 CI jobs PASS** (`Flutter Android CI` và `Backend Dart CI`) trên feature branch.
10. **Fetch `origin/develop` mới nhất:** `git fetch origin`
11. **Fast-forward `develop`** nếu không phân kỳ:
    ```powershell
    git switch develop
    git pull --ff-only origin develop
    git merge --ff-only <ten-nhanh>
    ```
12. **Push `develop` trực tiếp:** `git push origin develop`
13. **Chờ CI trên `develop` PASS** hoàn toàn.
14. **Post-integration verification** (kiểm tra `develop HEAD`, working tree sạch).
15. **Đóng Issue** (`gh issue close <id>`) với commit SHA & link CI run.
16. **Chuyển Issue sang `Done`** trên GitHub Project #3.

---

## 2. Xử lý khi `develop` đã phân kỳ (nhiều thành viên xong cùng lúc)

Leader điều phối thứ tự tích hợp vào `develop`. Nếu `origin/develop` đã có commit mới từ thành viên khác:
1. Tạo integration branch từ `origin/develop`:
   ```powershell
   git fetch origin
   git switch -c int/iss-xx-integration origin/develop
   ```
2. Merge feature branch của bạn vào integration branch và xử lý conflict an toàn.
3. Chạy lại toàn bộ `verify-project.ps1` trên integration branch.
4. Push integration branch lên GitHub và chờ cả 2 CI jobs PASS.
5. Fast-forward `develop` từ integration branch và push `develop`.
