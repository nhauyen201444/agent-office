# Vai trò các agent và cách giao việc

agent-office không có một bộ agent cố định. Mỗi project có **đội riêng**, dựng từ **gói khởi tạo** hoặc chọn từng agent trong **thư viện** (`templates/library/`). Các agent phối hợp theo **quy trình** (`internal/workflow/builtin/`), và mọi việc có hậu quả đều qua **cổng duyệt** của người. Tài liệu này vẽ lại các vai và luồng giao việc chính, đọc từ mã nguồn.

Trên dashboard có thể xem đội đang làm gì ở **Văn phòng 3D** ([CAI-DAT.md](CAI-DAT.md#6-văn-phòng-3d)).

## 1. Toàn cảnh: người, office và agent

```mermaid
flowchart TB
  Nguoi((Bạn)) -- chat / bot Discord, Telegram / webhook --> Office
  subgraph Office[office: server Go]
    Kich[Lịch · Webhook · Bot · Giám sát · Burn] --> Job[Job]
    Chat[Chat của project] --> Job
    Job --> Agent[Agent được chọn]
    Agent -- workflow_delegate / delegate --> Agent2[Agent khác]
    Agent --> Quyen{Quyền của agent}
    Quyen -- được phép --> Lam[Đọc, sửa trong worktree, chạy lệnh]
    Quyen -- cần duyệt --> The[Thẻ duyệt]
  end
  The -- Duyệt / Từ chối / Bỏ qua --> Nguoi
  Lam -- diff đã duyệt --> Repo[(Repo của bạn)]
```

- **Job**: mỗi lượt chat, lần chạy lịch, lần Burn là một job, gắn với một agent. Văn phòng 3D lấy trạng thái agent từ job: job `running` là đang làm, `needs_input` là chờ bạn.
- **Worktree**: mỗi chat có bản sao git riêng, agent sửa ở đó; chỉ diff đã duyệt mới vào repo.
- **Quyền** đặt theo từng hành động (đọc, sửa, chạy lệnh X, push, khởi động lại container…). Ngoài danh sách cho phép thì thành thẻ duyệt.

## 2. Ba mô hình đội khi tạo project

| Mô hình | Đội | Khi nào dùng |
|---|---|---|
| **Solo** | 1 agent Trợ lý làm mọi việc | Việc nhỏ, một người |
| **Team** | Trưởng nhóm + kỹ sư + reviewer (+ QA…) | Dự án code thường ngày |
| **Hội đồng / Tam quyền** | Lập kế hoạch, Thực thi, Giám sát có biểu quyết và phủ quyết | Việc rủi ro, cần kiểm soát chéo |

Ngoài ra là các mẫu trong thư viện (`office packs`): Startup, Marketing, Bán hàng, Chăm sóc khách hàng, Blog SEO, TikTok, Nghiên cứu, Học ngoại ngữ…

### Team (ví dụ project code)

```mermaid
flowchart LR
  Nguoi((Bạn)) --> TL[Trưởng nhóm<br/>điều phối, chốt, báo cáo]
  TL -- giao việc --> FE[Frontend Developer<br/>giao diện, a11y]
  TL -- giao việc --> BE[Backend Developer<br/>API, dữ liệu]
  FE -- diff --> CR[Code Reviewer<br/>lỗi, bảo mật, dễ đọc]
  BE -- diff --> CR
  CR -- nhận xét --> TL
  TL -- kết luận + diff chờ duyệt --> Nguoi
```

### Startup / Văn phòng giám sát (`@agentoffice/startup/oversight`)

| Agent | Vai | Model |
|---|---|---|
| Tổng giám đốc | Chia việc, chọn người làm từng việc, nghiệm thu, đo, báo cáo | mạnh |
| Thực thi | Làm việc được giao: code, tài liệu, nội dung; kiểm trước khi báo xong | mạnh |
| Kiểm soát | Soát độc lập kết quả, phản biện quyết định (model **khác hãng**) | mạnh |
| Nghiên cứu | Tìm và đánh giá thông tin trên mạng, tách khỏi quyền cao | cân bằng |

```mermaid
flowchart TB
  Nguoi((Chủ tịch: bạn)) -- mục tiêu --> CEO[Tổng giám đốc]
  CEO -- "delegate + task_id" --> TT[Thực thi]
  CEO -- cần thông tin --> NC[Nghiên cứu]
  NC -- nguồn + đánh giá --> CEO
  TT -- kết quả --> KS[Kiểm soát<br/>model khác hãng]
  KS -- đạt / trả lại --> CEO
  CEO -- nghiệm thu, gộp nhánh --> Bang[(Bảng việc, chỉ số, thu chi)]
  CEO -- chỉ hỏi khi tiêu tiền thật<br/>hoặc đưa ra bên ngoài --> Nguoi
  Lich[Lịch điều phối 5 phút<br/>chỉ chạy khi bảng việc đổi] --> CEO
```

Mẫu Startup đầy đủ có thêm đơn vị (Sản phẩm, Kỹ thuật, Marketing, Bán hàng, Chăm sóc khách hàng), mỗi đơn vị là một project liên kết có trưởng đơn vị, Thực thi, Kiểm soát và bảng việc riêng. Tổng giám đốc giao cho trưởng đơn vị, trưởng đơn vị chọn người làm.

## 3. Phân cấp giám sát hệ thống (`templates/roles/`)

Dùng cho project giám sát (log, chỉ số, sự cố):

```mermaid
flowchart TB
  D[Director<br/>cấp 1 · model mạnh nhất<br/>kết luận, trình bày cho người]
  D --> M1[Tech lead<br/>lỗi, regression, nguyên nhân gốc]
  D --> M2[Data analyst<br/>chỉ số kinh doanh, tác động]
  D --> M3[Risk & security<br/>thanh toán, lạm dụng, dữ liệu nhạy cảm]
  M1 <-- hỏi chéo --> M2
  M2 <-- nghi gian lận --> M3
  M1 --> W1[Worker<br/>cấp 3 · model rẻ<br/>chỉ lấy dữ liệu, trả JSON]
  M2 --> W2[Worker]
  M3 --> W3[Worker]
```

| Cấp | Được làm | Không được |
|---|---|---|
| Director | Nhận escalate, mở incident/tranh luận, tổng hợp, báo cáo cho người | Tự lấy dữ liệu, ép đồng thuận |
| Manager | Theo dõi góc nhìn của mình, giả thuyết có mức tự tin, escalate theo ngưỡng | Kết luận thay Director |
| Worker | Lấy đúng dữ liệu được hỏi bằng tool được cấp | Bịa dữ liệu, suy diễn |

## 4. Quy trình phối hợp (gõ `/tên` trong chat)

| Lệnh | Tên | Vai tham gia | Dùng khi |
|---|---|---|---|
| `/handoff` | Giao lại | Người nhận (quyền sửa) | Giao trọn việc cho agent khác, kèm bàn giao đủ bối cảnh |
| `/advisor` | Cố vấn | Cố vấn (model khác hãng) | Cần ý kiến thứ hai, không giao việc |
| `/council` | Hội đồng | Thành viên A, B (khác hãng, chạy song song) | Bế tắc, cần tìm nguyên nhân gốc |
| `/council-3` | Hội đồng 3 bên | Lập kế hoạch, Thực thi, Giám sát (phủ quyết) | Việc quan trọng cần tam quyền |
| `/feature` | Làm tính năng | Lập kế hoạch, Phản biện, Thực thi, Review | Từ yêu cầu tới code đã build/test |
| `/website` | Làm website | Chiến lược, Nội dung, Dựng trang, Thiết kế, Kiểm tra | Website doanh nghiệp từ đầu |

Thư viện còn hơn 30 quy trình khác: `/bugfix`, `/review-pr`, `/fix-tests`, `/incident-response`, `/security-assessment`, `/migration-plan`, `/write-content`… Xem trang **Quy trình** trên dashboard.

### Làm tính năng (`/feature`)

```mermaid
sequenceDiagram
  participant B as Bạn
  participant DP as Điều phối (chat)
  participant KH as Lập kế hoạch
  participant PB as Phản biện (khác hãng)
  participant TT as Thực thi
  participant RV as Review (khác hãng)
  B->>DP: /feature + yêu cầu
  DP->>KH: brief: kết quả, ràng buộc, tiêu chí xong
  KH-->>DP: kế hoạch
  DP->>PB: soát kế hoạch
  PB-->>KH: điểm cần sửa (nếu có)
  DP->>B: Cổng duyệt kế hoạch
  B-->>DP: Duyệt
  DP->>TT: làm trong worktree
  TT-->>DP: diff
  DP->>RV: review diff
  RV-->>TT: sửa (nếu cần)
  DP->>DP: Cổng build/test phải đạt
  DP->>B: diff + kết quả chờ duyệt gộp
```

### Hội đồng 3 bên (`/council-3`)

```mermaid
flowchart LR
  LKH[Lập kế hoạch<br/>lập pháp] -- kế hoạch --> Vote1{Biểu quyết<br/>2/3, Giám sát phủ quyết}
  Vote1 -- không qua, tối đa 2 lần --> LKH
  Vote1 -- thông qua --> TT[Thực thi<br/>hành pháp]
  TT -- kết quả + bằng chứng --> GS[Giám sát<br/>tư pháp, khác Thực thi]
  GS --> Vote2{Biểu quyết nghiệm thu}
  Vote2 -- phủ quyết --> TT
  Vote2 -- đạt --> Xong[workflow_done]
```

## 5. Công cụ giao việc giữa agent

| Công cụ | Ai dùng | Tác dụng |
|---|---|---|
| `workflow_delegate` | Điều phối trong quy trình | Giao việc cho một vai, kèm brief tự đủ (kết quả, ràng buộc, đã thử, tiêu chí xong) |
| `workflow_ask` | Điều phối | Hỏi một vai và chờ trả lời (Cố vấn) |
| `workflow_send` | Điều phối | Gửi thêm ý kiến, điểm cần sửa cho vai đang làm |
| `workflow_vote` | Hội đồng 3 bên | Biểu quyết theo quorum, có phủ quyết |
| `workflow_gate` | Điều phối | Mở cổng chờ người duyệt hoặc chờ build/test |
| `workflow_done` | Điều phối | Kết thúc, ghi tóm tắt và đầu ra |
| `delegate` (+ `task_id`) | Tổng giám đốc, trưởng nhóm | Giao một việc trên bảng việc; office tự chuyển việc sang đang làm rồi xong |
| `handoff` | Trợ lý office | Mở chat của project với tin nhắn soạn sẵn để bạn gửi |

Quy tắc chung của mọi brief: nêu **kết quả cần đạt**, không chỉ sẵn file nào hàm nào phải sửa; người nhận đọc code rồi tự quyết. Vai có `differ_from` được office gán model khác hãng với vai kia để kiểm tra chéo thật sự.
