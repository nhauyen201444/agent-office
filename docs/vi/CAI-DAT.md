# Cài đặt và sử dụng agent-office

Tài liệu này hướng dẫn cài agent-office trên Windows, macOS và Linux, chạy **bằng Docker** hoặc **không cần Docker**, rồi dùng văn phòng (kể cả **Văn phòng 3D**). Cách nhanh nhất là cài 1 click ở mục 1.

Mục lục: [1. Cài 1 click](#1-cài-1-click) · [2. Chọn Docker hay không Docker](#2-chọn-docker-hay-không-docker) · [3. Cài thủ công](#3-cài-thủ-công) · [4. Cấu hình và chỗ điền khóa](#4-cấu-hình-và-chỗ-điền-khóa) · [5. Dùng lần đầu](#5-dùng-lần-đầu) · [6. Văn phòng 3D](#6-văn-phòng-3d) · [7. Bật, tắt, cập nhật, gỡ](#7-bật-tắt-cập-nhật-gỡ) · [8. Xử lý sự cố](#8-xử-lý-sự-cố)

Sơ đồ vai trò các agent và cách họ giao việc cho nhau: [VAI-TRO-AGENT.md](VAI-TRO-AGENT.md).

---

## 1. Cài 1 click

### Windows 10 (bản 2004 trở lên) hoặc Windows 11

1. Tải mã nguồn: trên GitHub bấm **Code → Download ZIP** rồi giải nén, hoặc `git clone https://github.com/nhauyen201444/agent-office.git`.
2. Mở thư mục vừa có, **bấm đúp `CaiDat-1Click.bat`**.
3. Chọn `1` (Docker) hoặc `2` (Không Docker), hoặc bấm Enter để lấy lựa chọn gợi ý.
4. Chờ script làm xong. Trình duyệt tự mở **http://localhost:2704**.

Script tự làm:

| Bước | Docker | Không Docker |
|---|---|---|
| Thiếu phần mềm | Hỏi rồi cài Docker Desktop bằng `winget` | Cài WSL2 + Ubuntu (lần đầu Windows hỏi quyền admin), rồi Go, Node 22, pnpm trong Ubuntu |
| Cấu hình | Tạo `.env` từ `.env.example` | Dùng mặc định, dữ liệu ở `~/.agent-office` trong Ubuntu |
| Build và chạy | `docker compose up -d --build` | `scripts/install.sh` rồi `office run` trong một cửa sổ thu nhỏ |
| Sau khi xong | Mở trình duyệt, tạo lối tắt **Agent Office** trên Desktop | Như bên trái |

Lần sau chỉ cần bấm lối tắt **Agent Office** trên Desktop (hoặc `CaiDat-1Click.bat -Start`) để bật lại và mở trình duyệt.

> Lần đầu cài WSL2 hay Docker Desktop, Windows có thể đòi khởi động lại. Khởi động lại, mở Ubuntu (hoặc Docker Desktop) một lần, rồi bấm đúp `CaiDat-1Click.bat` lần nữa: script làm tiếp từ chỗ dở.

Chạy từ PowerShell thay cho bấm đúp:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\one-click.ps1 -Mode docker   # hoặc -Mode native
powershell -ExecutionPolicy Bypass -File scripts\one-click.ps1 -Start         # chỉ bật lại
```

### macOS và Linux

```bash
git clone https://github.com/nhauyen201444/agent-office.git
cd agent-office
./cai-dat.sh            # hỏi chọn 1) Docker hay 2) Không Docker
```

Hoặc chọn thẳng: `./cai-dat.sh docker`, `./cai-dat.sh native`. Lần sau: `./cai-dat.sh start` để bật, `./cai-dat.sh stop` để tắt. Thêm `--no-browser` nếu không muốn tự mở trình duyệt.

Chế độ không Docker tự cài Go, Node 22 và pnpm vào `~/.local` khi thiếu (không cần `sudo`) và chạy office ở chế độ nền, log ở `~/.agent-office/office.log`. Chế độ Docker cần Docker đã chạy sẵn: Docker Desktop trên macOS, Docker Engine trên Linux.

---

## 2. Chọn Docker hay không Docker

| | Docker | Không Docker |
|---|---|---|
| Cần cài | Docker Desktop / Docker Engine | Không cần gì (script tự cài Go, Node, pnpm); Windows cần WSL2 |
| Agent dùng AI qua | API key (Anthropic, OpenAI, tương thích OpenAI) | API key **và** Claude Code / Codex CLI đã đăng nhập trên máy |
| Agent sửa code repo trên máy | Chỉ thư mục mount vào container | Mọi thư mục trên máy (theo quyền bạn cấp) |
| Tìm ghi chú theo nghĩa (Cognee) | Có sẵn (service `cognee`, cần ~8 GB RAM cho Docker) | Tùy chọn: `scripts/install.sh --with-cognee` |
| Tự cập nhật từ dashboard | Không (dùng `git pull` + build lại) | Có (Quản trị → Cập nhật office) |
| Nên dùng khi | Chạy trên server, muốn tách biệt, dễ gỡ | Máy cá nhân làm việc với code hằng ngày |

Gợi ý: máy cá nhân dùng **Không Docker** để agent dùng được Claude Code / Codex sẵn có; server dùng **Docker**.

---

## 3. Cài thủ công

### Không Docker

Cần git. Go ≥ 1.27, Node 22 và pnpm thì `scripts/install.sh` tự cài nếu thiếu.

```bash
scripts/install.sh            # kiểm tra, cài Go/Node/pnpm, build bin/office và dashboard
./bin/office run              # API :8787 + dashboard http://localhost:2704
```

Đã có đủ công cụ thì build bằng Makefile: `make build && make ui-install && make ui-build`, rồi `./bin/office run`.

Windows không dùng 1 click: `powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Run` (cài WSL2 + Ubuntu nếu thiếu, chép repo vào Ubuntu và chạy `install.sh` trong đó).

Tự bật cùng máy (macOS LaunchAgent, Linux systemd user):

```bash
./bin/office service install --now
./bin/office service status
```

### Docker

```bash
cp .env.example .env
docker compose up -d --build
docker compose ps                 # office, dashboard, cognee đều Up
```

Compose chạy 3 service:

| Service | Việc | Cổng |
|---|---|---|
| `office` | Server API Go, dữ liệu SQLite trong volume `office-data` | 8787 (chỉ trong mạng compose) |
| `dashboard` | Giao diện Nuxt | `DASHBOARD_PORT` (mặc định 2704) |
| `cognee` | Tìm ghi chú agent theo nghĩa | chỉ trong mạng compose |

Tạo sẵn tài khoản admin thay cho `admin` / `admin` (tùy chọn):

```bash
docker compose exec office office user create --email ban@example.com
```

Dùng thật trên mạng: đặt một reverse proxy có HTTPS phía trước và sửa `OFFICE_PUBLIC_URL` trong `.env` thành địa chỉ https đó.

---

## 4. Cấu hình và chỗ điền khóa

### File `.env` (chỉ chế độ Docker)

| Biến | Mặc định | Ý nghĩa |
|---|---|---|
| `OFFICE_PUBLIC_URL` | `http://localhost:2704` | Địa chỉ người dùng mở dashboard (https khi có TLS) |
| `DASHBOARD_PORT` | `2704` | Cổng dashboard trên máy |
| `TZ` | `Asia/Ho_Chi_Minh` | Múi giờ cho lịch chạy |
| `LLM_API_KEY` | trống | Khóa LLM cho Cognee dựng đồ thị (đỡ RAM). **Anh tự điền**, có thể để trống |

Sửa xong chạy lại `docker compose up -d`.

### Khóa AI: điền trên dashboard, không điền vào file

Agent cần ít nhất một **Kết nối AI**. Khóa được lưu mã hóa trong office, không nằm trong repo.

1. Mở **Kết nối AI** ở menu trái.
2. Chọn loại kết nối và điền khóa:

| Loại | Điền gì | Ghi chú |
|---|---|---|
| Claude Code (CLI) | Không cần khóa | Chỉ chế độ không Docker; máy đã chạy `claude` và đăng nhập |
| Codex (CLI) | Không cần khóa | Chỉ chế độ không Docker; máy đã đăng nhập `codex` |
| Anthropic API | Khóa `sk-ant-…` | Lấy ở console.anthropic.com |
| OpenAI API | Khóa `sk-…` | Lấy ở platform.openai.com |
| Tương thích OpenAI | Base URL (+ khóa nếu có) | Ollama, OpenRouter, Groq… |

3. Bấm **Kiểm tra** để thử kết nối.

Thêm từ dòng lệnh (không Docker):

```bash
./bin/office provider add --kind claude_cli --name "Claude Code"
echo "$ANTHROPIC_API_KEY" | ./bin/office provider add --kind anthropic --name "Claude API" --api-key-stdin
```

Bot Discord/Telegram, webhook và MCP có khóa riêng: điền trong trang tương ứng của dashboard (Tự động, MCP).

---

## 5. Dùng lần đầu

1. Mở **http://localhost:2704**, đăng nhập **`admin` / `admin`**. Office bắt đặt email và mật khẩu riêng ngay lần đầu.
2. Làm theo checklist trên trang **Tổng quan**:
   1. **Kết nối AI**: thêm ít nhất một kết nối (mục 4).
   2. **Project**: thêm thư mục code, dán link git để clone, hoặc tạo trợ lý không thư mục.
   3. **Gói khởi tạo**: chọn Solo, Team, Hội đồng, hoặc mẫu trong thư viện (Startup, Marketing, Bán hàng…). Có thể để *Thiết lập bằng AI* đọc repo và đề xuất đội.
3. Mở **Chat** của project và giao việc đầu tiên, ví dụ "Đọc repo và tóm tắt kiến trúc".

Những thao tác hay dùng:

| Muốn | Làm |
|---|---|
| Gọi một agent cụ thể | Gõ `@tên` trong chat |
| Cho nhiều agent phối hợp | Gõ `/handoff`, `/advisor`, `/council`, `/feature`, `/website`… (xem [VAI-TRO-AGENT.md](VAI-TRO-AGENT.md)) |
| Duyệt thay đổi code | Thẻ diff trong chat: **Duyệt / Từ chối / Bỏ qua** |
| Chạy theo lịch, webhook, bot | Trang **Tự động** |
| Để agent tự tìm việc làm | Trang **Việc** của project, bật **Burn** |
| Xem chi phí | Trang **Chi phí** |
| Xem cả văn phòng làm việc | **Văn phòng 3D** (mục 6) |

Dòng lệnh hay dùng (không Docker; với Docker thêm `docker compose exec office` phía trước):

| Lệnh | Tác dụng |
|---|---|
| `office init <thư-mục> --template @agentoffice/startup` | Thêm project từ mẫu (xem `office packs`) |
| `office project list` | Liệt kê project |
| `office provider list` / `test` | Kết nối AI |
| `office user create / passwd` | Tài khoản dashboard |
| `office backup` | Sao lưu database và khóa mã hóa |

---

## 6. Văn phòng 3D

Menu trái → **Văn phòng 3D** (hoặc mở thẳng **http://localhost:2704/office3d**).

- Mỗi **project là một phòng**, mỗi **agent là một nhân vật** có bàn làm việc riêng, màu áo theo màu avatar của agent.
- **Đang làm việc** (có job đang chạy): ngồi vào bàn, gõ phím, màn hình sáng xanh, bong bóng ghi tên việc.
- **Chờ bạn** (job cần người trả lời hoặc duyệt): ngồi bàn, giơ tay, màn hình cam, bong bóng có dấu `!`.
- **Rảnh**: ra khu sofa, thỉnh thoảng đi lại.
- **Tạm dừng** (agent bị tắt): áo xám.
- Kéo chuột để xoay, cuộn để phóng to, bấm vào một agent để xem việc đang làm và mở chat của project. Ô chọn phía trên lọc theo project.

Trang tự cập nhật khi có job mới hoặc job xong, không cần tải lại.

Xem thử không cần cài: trang mô phỏng với dữ liệu mẫu (link trong PR).

---

## 7. Bật, tắt, cập nhật, gỡ

| Việc | Windows 1 click | macOS / Linux 1 click | Docker thủ công | Không Docker thủ công |
|---|---|---|---|---|
| Bật | Lối tắt **Agent Office** | `./cai-dat.sh start` | `docker compose up -d` | `./bin/office run` |
| Tắt | Docker: `docker compose stop`; không Docker: đóng cửa sổ "agent-office" | `./cai-dat.sh stop` | `docker compose stop` | `Ctrl+C` |
| Cập nhật | `git pull` rồi bấm đúp `CaiDat-1Click.bat` | `git pull && ./cai-dat.sh docker` (hoặc `native`) | `git pull && docker compose up -d --build` | Dashboard: Quản trị → Cập nhật office |
| Log | `docker compose logs -f` | `~/.agent-office/office.log` | `docker compose logs -f office` | ngay trong terminal |

Gỡ:

- Docker: `docker compose down` (giữ dữ liệu) hoặc `docker compose down -v` (xóa luôn dữ liệu trong volume).
- Không Docker: xóa thư mục repo và `~/.agent-office` (dữ liệu). Go/Node script đã cài nằm ở `~/.local/go`, `~/.local/node`.
- Windows: xóa lối tắt Desktop và `%LOCALAPPDATA%\agent-office`.

Sao lưu trước khi gỡ: `office backup`.

---

## 8. Xử lý sự cố

| Hiện tượng | Cách xử lý |
|---|---|
| Bấm đúp `.bat` cửa sổ đóng ngay | Chuột phải → **Run as administrator**, hoặc chạy lệnh PowerShell ở mục 1 để xem lỗi |
| "Docker chưa chạy" | Mở Docker Desktop, chờ biểu tượng cá voi đứng yên, chạy lại |
| Build Docker lâu | Lần đầu tải image Go, Node, Cognee và chạy test: 5–20 phút là bình thường |
| Cognee hết bộ nhớ | Cho Docker ≥ 8 GB RAM, hoặc điền `LLM_API_KEY` trong `.env` |
| Cổng 2704 bận | Docker: đổi `DASHBOARD_PORT` trong `.env`. Không Docker: `office run --ui-port 2805` |
| WSL vừa cài, script dừng | Khởi động lại Windows, mở Ubuntu một lần để tạo user, chạy lại |
| Quên mật khẩu | `office user passwd --email …` |
| Agent không trả lời | Trang **Kết nối AI** → **Kiểm tra**; xem trang **Job** để đọc lỗi |
| Văn phòng 3D trống | Project chưa có agent: thêm agent ở tab Agent của project hoặc chọn gói khởi tạo |
| Văn phòng 3D đen / không xoay | Trình duyệt cần WebGL: dùng Chrome, Edge hoặc Firefox bản mới, bật tăng tốc phần cứng |
