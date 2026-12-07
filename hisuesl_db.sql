-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: May 14, 2026 at 09:34 AM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `hisuesl_db`
--

-- --------------------------------------------------------

--
-- Table structure for table `admin_users`
--

CREATE TABLE `admin_users` (
  `id` int(11) NOT NULL,
  `username` varchar(100) NOT NULL,
  `password` varchar(255) NOT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Dumping data for table `admin_users`
--

INSERT INTO `admin_users` (`id`, `username`, `password`, `created_at`) VALUES
(1, 'admin', '$2y$10$1ZZ9Aa4RYNJdnfrMTOSYNeUv14h9vUiPRoNZxxYTcnyzHbxD642YO', '2026-04-22 08:22:46');

-- --------------------------------------------------------

--
-- Table structure for table `learning_stats`
--

CREATE TABLE `learning_stats` (
  `id` int(11) NOT NULL,
  `stat_date` date NOT NULL,
  `new_users` int(11) DEFAULT 0,
  `quizzes_taken` int(11) DEFAULT 0,
  `total_points` int(11) DEFAULT 0,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- --------------------------------------------------------

--
-- Table structure for table `questions`
--

CREATE TABLE `questions` (
  `id` varchar(20) NOT NULL,
  `unit_id` int(11) NOT NULL,
  `type` varchar(50) NOT NULL,
  `question_text` text NOT NULL,
  `correct_answer` text NOT NULL,
  `options` longtext CHARACTER SET utf8mb4 COLLATE utf8mb4_bin DEFAULT NULL CHECK (json_valid(`options`)),
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Dumping data for table `questions`
--

INSERT INTO `questions` (`id`, `unit_id`, `type`, `question_text`, `correct_answer`, `options`, `created_at`, `updated_at`) VALUES
('', 5, 'listening', 'Basketball', 'Bóng rổ', '[\"Bóng bàn\", \"Bóng chày\", \"Bóng rổ\", \"Bóng đá\"]', '2026-05-14 07:16:40', '2026-05-14 07:16:40'),
('q1_1', 1, 'multipleChoice', 'Từ nào có nghĩa là \'Giới thiệu\'?', 'Introduce', '[\"Introduce\", \"Interview\", \"Internet\", \"Inside\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_10', 1, 'arrange', 'Sắp xếp: \'Hẹn gặp lại bạn sau\'', '[\"See\", \"you\", \"later\"]', '[\"later\", \"See\", \"you\", \"meet\", \"soon\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_2', 1, 'typing', 'Họ (tên) tiếng Anh là gì?', 'Surname', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_3', 1, 'listening', 'Nationality', 'Quốc tịch', '[\"Quốc tịch\", \"Quốc gia\", \"Thành phố\", \"Ngôn ngữ\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_4', 1, 'arrange', 'Sắp xếp: \'Rất vui được gặp bạn\'', '[\"Nice\", \"to\", \"meet\", \"you\"]', '[\"you\", \"Nice\", \"see\", \"meet\", \"to\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_5', 1, 'multipleChoice', 'Từ \'Neighbor\' nghĩa là gì?', 'Hàng xóm', '[\"Người lạ\", \"Bạn bè\", \"Hàng xóm\", \"Đồng nghiệp\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_6', 1, 'arrange', 'Sắp xếp: \'Biệt danh của tôi là Cat\'', '[\"My\", \"nickname\", \"is\", \"Cat\"]', '[\"is\", \"Cat\", \"name\", \"My\", \"nickname\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_7', 1, 'listening', 'Stranger', 'Người lạ', '[\"Người quen\", \"Người lạ\", \"Sức mạnh\", \"Đường phố\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_8', 1, 'typing', 'Địa chỉ (tiếng Anh là gì?)', 'Address', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q1_9', 1, 'multipleChoice', 'Hành động \'Shake hands\' là gì?', 'Bắt tay', '[\"Vẫy tay\", \"Bắt tay\", \"Ôm\", \"Cúi chào\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_1', 2, 'multipleChoice', 'Ẩm ướt trong tiếng Anh là gì', 'Humid', '[\"Humid\", \"Human\", \"Hot\", \"Heat\"]', '2026-04-21 05:59:23', '2026-05-14 06:49:45'),
('q2_10', 2, 'arrange', 'Sắp xếp: \'Khí hậu thì nhiệt đới\'', '[\"The\", \"climate\", \"is\", \"tropical\"]', '[\"is\", \"The\", \"climate\", \"tropical\", \"hot\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_2', 2, 'listening', 'Forecast', 'Dự báo', '[\"Dự báo\", \"Rừng cây\", \"Cơn bão\", \"Phía trước\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_3', 2, 'arrange', 'Sắp xếp: \'Hôm nay trời nắng\'', '[\"It\", \"is\", \"sunny\", \"today\"]', '[\"sun\", \"It\", \"sunny\", \"today\", \"is\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_4', 2, 'typing', 'Nhiệt độ (tiếng Anh là gì?)', 'Temperature', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_5', 2, 'multipleChoice', 'Mùa nào lá thường rụng?', 'Autumn', '[\"Spring\", \"Summer\", \"Autumn\", \"Winter\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_6', 2, 'arrange', 'Sắp xếp: \'Đừng quên cây dù\'', '[\"Do not\", \"forget\", \"the\", \"umbrella\"]', '[\"umbrella\", \"the\", \"forget\", \"Do not\", \"rain\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_7', 2, 'listening', 'Stormy', 'Có bão', '[\"Có nắng\", \"Có bão\", \"Có tuyết\", \"Có gió\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_8', 2, 'typing', 'Áo mưa (tiếng Anh là gì?)', 'Raincoat', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q2_9', 2, 'multipleChoice', '\'Freezing\' nghĩa là gì?', 'Lạnh cóng', '[\"Mát mẻ\", \"Lạnh cóng\", \"Đóng băng\", \"Nóng bức\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_1', 3, 'multipleChoice', 'Khoảng thời gian 100 năm?', 'Century', '[\"Decade\", \"Century\", \"Millennium\", \"Year\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_10', 3, 'arrange', 'Sắp xếp: \'Chúng tôi dậy lúc bình minh\'', '[\"We\", \"woke up\", \"at\", \"dawn\"]', '[\"at\", \"We\", \"dawn\", \"woke up\", \"sun\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_2', 3, 'listening', 'Schedule', 'Lịch trình', '[\"Trường học\", \"Lịch trình\", \"Kỹ năng\", \"Thước đo\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_3', 3, 'arrange', 'Sắp xếp: \'Tôi đi ngủ lúc nửa đêm\'', '[\"I\", \"go to\", \"bed\", \"at\", \"midnight\"]', '[\"midnight\", \"at\", \"go to\", \"I\", \"bed\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_4', 3, 'typing', 'Cuối tuần (tiếng Anh là gì?)', 'Weekend', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_5', 3, 'multipleChoice', '\'Immediately\' nghĩa là gì?', 'Ngay lập tức', '[\"Thỉnh thoảng\", \"Ngay lập tức\", \"Gần đây\", \"Từ từ\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_6', 3, 'arrange', 'Sắp xếp: \'Bây giờ là 3 giờ 15\'', '[\"It is\", \"a\", \"quarter\", \"past\", \"three\"]', '[\"three\", \"quarter\", \"past\", \"It is\", \"a\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_7', 3, 'listening', 'Calendar', 'Lịch', '[\"Lịch\", \"Máy tính\", \"Bàn phím\", \"Danh sách\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_8', 3, 'typing', 'Cuộc hẹn (tiếng Anh là gì?)', 'Appointment', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q3_9', 3, 'multipleChoice', 'Người luôn đúng giờ là người?', 'Punctual', '[\"Late\", \"Punctual\", \"Early\", \"Lazy\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_1', 4, 'multipleChoice', 'Người tính tiền tại quầy gọi là?', 'Cashier', '[\"Customer\", \"Cashier\", \"Manager\", \"Staff\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_10', 4, 'arrange', 'Sắp xếp: \'Bạn có thẻ tín dụng không?\'', '[\"Do\", \"you\", \"have\", \"a\", \"credit card\"]', '[\"card\", \"credit\", \"have\", \"Do\", \"you\", \"a\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_2', 4, 'listening', 'Receipt', 'Hóa đơn', '[\"Công thức\", \"Hóa đơn\", \"Nhận lấy\", \"Tiền lẻ\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_3', 4, 'typing', 'Đắt tiền (trái nghĩa với Cheap)', 'Expensive', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_4', 4, 'arrange', 'Sắp xếp: \'Cái này quá đắt\'', '[\"This\", \"is\", \"too\", \"expensive\"]', '[\"expensive\", \"too\", \"This\", \"is\", \"cheap\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_5', 4, 'multipleChoice', 'Hành động trả giá để mua rẻ hơn?', 'Bargain', '[\"Purchase\", \"Refund\", \"Bargain\", \"Discount\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_6', 4, 'arrange', 'Sắp xếp: \'Phòng thử đồ ở đâu?\'', '[\"Where\", \"is\", \"the\", \"fitting room\"]', '[\"room\", \"fitting\", \"Where\", \"the\", \"is\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_7', 4, 'listening', 'Discount', 'Giảm giá', '[\"Tăng giá\", \"Giảm giá\", \"Miễn phí\", \"Hết hàng\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_8', 4, 'typing', 'Ví tiền (tiếng Anh là gì?)', 'Wallet', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q4_9', 4, 'multipleChoice', 'Khi trả lại hàng, bạn nhận được gì?', 'Refund', '[\"Receipt\", \"Refund\", \"Discount\", \"Gift\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_1', 5, 'multipleChoice', 'Người huấn luyện đội bóng?', 'Coach', '[\"Referee\", \"Coach\", \"Athlete\", \"Captain\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_10', 5, 'arrange', 'Sắp xếp: \'Tôi chạy bộ mỗi sáng\'', '[\"I\", \"go\", \"jogging\", \"every\", \"morning\"]', '[\"jogging\", \"morning\", \"go\", \"I\", \"every\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_2', 5, 'listening', 'Victory', 'Chiến thắng', '[\"Thất bại\", \"Chiến thắng\", \"Hòa\", \"Giải đấu\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_3', 5, 'arrange', 'Sắp xếp: \'Bơi lội tốt cho sức khỏe\'', '[\"Swimming\", \"is\", \"good\", \"for\", \"health\"]', '[\"health\", \"good\", \"for\", \"Swimming\", \"is\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_4', 5, 'typing', 'Sân vận động (tiếng Anh là gì?)', 'Stadium', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_5', 5, 'multipleChoice', 'Người thi đấu đối đầu với bạn?', 'Opponent', '[\"Teammate\", \"Opponent\", \"Audience\", \"Fan\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_6', 5, 'arrange', 'Sắp xếp: \'Chúng tôi đã thắng giải đấu\'', '[\"We\", \"won\", \"the\", \"tournament\"]', '[\"tournament\", \"won\", \"the\", \"We\", \"game\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_7', 5, 'listening', 'Athlete', 'Vận động viên', '[\"Khán giả\", \"Vận động viên\", \"Huấn luyện viên\", \"Trọng tài\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_8', 5, 'typing', 'Cơ bắp (tiếng Anh là gì?)', 'Muscle', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q5_9', 5, 'multipleChoice', 'Người thổi còi trong trận đấu?', 'Referee', '[\"Coach\", \"Referee\", \"Player\", \"Manager\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_1', 6, 'multipleChoice', 'Tiền nhận được hàng tháng khi đi làm?', 'Salary', '[\"Bonus\", \"Salary\", \"Money\", \"Cash\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_10', 6, 'arrange', 'Sắp xếp: \'Tuyển thêm nhân viên\'', '[\"Recruit\", \"more\", \"staff\"]', '[\"staff\", \"more\", \"Recruit\", \"hire\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_2', 6, 'listening', 'Colleague', 'Đồng nghiệp', '[\"Cao đẳng\", \"Đồng nghiệp\", \"Sếp\", \"Khách hàng\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_3', 6, 'arrange', 'Sắp xếp: \'Tôi có một cuộc phỏng vấn\'', '[\"I\", \"have\", \"an\", \"interview\"]', '[\"interview\", \"a\", \"an\", \"have\", \"I\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_4', 6, 'typing', 'Kinh nghiệm (tiếng Anh là gì?)', 'Experience', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_5', 6, 'multipleChoice', 'Khi bạn già và ngừng làm việc hoàn toàn?', 'Retire', '[\"Resign\", \"Retire\", \"Fire\", \"Hire\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_6', 6, 'arrange', 'Sắp xếp: \'Ký vào hợp đồng\'', '[\"Sign\", \"the\", \"contract\"]', '[\"contract\", \"the\", \"Sign\", \"paper\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_7', 6, 'listening', 'Promotion', 'Thăng chức', '[\"Giáng chức\", \"Thăng chức\", \"Sa thải\", \"Tuyển dụng\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_8', 6, 'typing', 'Hạn chót (tiếng Anh là gì?)', 'Deadline', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q6_9', 6, 'multipleChoice', 'Người làm thuê gọi là gì?', 'Employee', '[\"Employer\", \"Employee\", \"Boss\", \"Director\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_1', 7, 'multipleChoice', 'Việc nhà tiếng Anh là gì?', 'Housework', '[\"Homework\", \"Housework\", \"Working\", \"Job\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_10', 7, 'arrange', 'Sắp xếp: \'Chuẩn bị bữa tối\'', '[\"Prepare\", \"dinner\"]', '[\"dinner\", \"Prepare\", \"make\", \"cook\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_2', 7, 'listening', 'Routine', 'Thói quen', '[\"Đường đi\", \"Thói quen\", \"Luật lệ\", \"Rễ cây\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_3', 7, 'arrange', 'Sắp xếp: \'Tôi thức dậy lúc 6 giờ\'', '[\"I\", \"wake up\", \"at\", \"6\", \"o\'clock\"]', '[\"wake up\", \"at\", \"I\", \"on\", \"6\", \"o\'clock\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_4', 7, 'typing', 'Giặt ủi (tiếng Anh là gì?)', 'Laundry', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_5', 7, 'multipleChoice', 'Commute nghĩa là gì?', 'Đi lại (đi làm)', '[\"Giao tiếp\", \"Đi lại (đi làm)\", \"Cộng đồng\", \"Máy tính\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_6', 7, 'arrange', 'Sắp xếp: \'Đánh răng hai lần\'', '[\"Brush\", \"teeth\", \"twice\"]', '[\"teeth\", \"twice\", \"Brush\", \"clean\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_7', 7, 'listening', 'Relax', 'Thư giãn', '[\"Làm việc\", \"Thư giãn\", \"Căng thẳng\", \"Ngủ\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_8', 7, 'typing', 'Rác thải (tiếng Anh là gì?)', 'Garbage', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q7_9', 7, 'multipleChoice', 'Giấc ngủ ngắn vào buổi trưa?', 'Nap', '[\"Sleep\", \"Nap\", \"Dream\", \"Rest\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_1', 8, 'multipleChoice', 'Nơi chứa rất nhiều sách để đọc?', 'Library', '[\"Laboratory\", \"Library\", \"Bookstore\", \"Classroom\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_10', 8, 'arrange', 'Sắp xếp: \'Mở sách giáo khoa ra\'', '[\"Open\", \"your\", \"textbook\"]', '[\"textbook\", \"your\", \"Open\", \"book\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_2', 8, 'listening', 'Knowledge', 'Kiến thức', '[\"Biết\", \"Kiến thức\", \"Thông minh\", \"Sự thật\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_3', 8, 'arrange', 'Sắp xếp: \'Cô ấy sẽ tốt nghiệp năm sau\'', '[\"She\", \"will\", \"graduate\", \"next\", \"year\"]', '[\"year\", \"next\", \"graduate\", \"will\", \"She\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_4', 8, 'typing', 'Học bổng (tiếng Anh là gì?)', 'Scholarship', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_5', 8, 'multipleChoice', 'Người đứng đầu một trường học?', 'Principal', '[\"Teacher\", \"Student\", \"Principal\", \"Janitor\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_6', 8, 'arrange', 'Sắp xếp: \'Cải thiện tiếng Anh của tôi\'', '[\"Improve\", \"my\", \"English\"]', '[\"my\", \"English\", \"Improve\", \"study\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_7', 8, 'listening', 'Assignment', 'Bài tập được giao', '[\"Bài kiểm tra\", \"Bài tập được giao\", \"Chữ ký\", \"Đánh giá\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_8', 8, 'typing', 'Đồng phục (tiếng Anh là gì?)', 'Uniform', '[]', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('q8_9', 8, 'multipleChoice', 'Trái nghĩa với \'Present\' (Có mặt) là?', 'Absent', '[\"Late\", \"Absent\", \"Early\", \"Here\"]', '2026-04-21 05:59:23', '2026-04-21 05:59:23');

-- --------------------------------------------------------

--
-- Table structure for table `topics`
--

CREATE TABLE `topics` (
  `id` int(11) NOT NULL,
  `title` varchar(255) NOT NULL,
  `description` text DEFAULT NULL,
  `image_path` varchar(255) DEFAULT NULL,
  `color` varchar(20) DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Dumping data for table `topics`
--

INSERT INTO `topics` (`id`, `title`, `description`, `image_path`, `color`, `created_at`, `updated_at`) VALUES
(1, 'Chào hỏi', 'Giới thiệu bản thân và làm quen với người mới.', 'assets/icons/handshake.png', '#4CB050', '2026-04-21 05:59:23', '2026-04-21 07:34:10'),
(2, 'Thời tiết', 'Nắng, mưa, bão tố và các mùa trong năm.', 'assets/icons/weather.png', '#03A9F4', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
(3, 'Thời gian', 'Quản lý thời gian, lịch trình.', 'assets/icons/clock.png', '#FF9800', '2026-04-21 05:59:23', '2026-04-22 06:57:24'),
(4, 'Mua sắm', 'Trả giá, quần áo, cửa hàng.', 'assets/icons/shopping.png', '#E91E63', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
(5, 'Thể thao', 'Các môn thể thao và rèn luyện sức khỏe.', 'assets/icons/sport.png', '#F44336', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
(6, 'Công việc', 'Nghề nghiệp, văn phòng và phỏng vấn.', 'assets/icons/job.png', '#795548', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
(7, 'Hoạt động thường ngày', 'Thói quen và sinh hoạt thường ngày.', 'assets/icons/daily.png', '#9C27B0', '2026-04-21 05:59:23', '2026-04-21 07:59:42'),
(8, 'Giáo dục', 'Trường học, bài tập và thi cử.', 'assets/icons/education.png', '#607D8B', '2026-04-21 05:59:23', '2026-04-21 05:59:23');

-- --------------------------------------------------------

--
-- Table structure for table `vocabularies`
--

CREATE TABLE `vocabularies` (
  `id` varchar(20) NOT NULL,
  `unit_id` int(11) NOT NULL,
  `word` varchar(255) NOT NULL,
  `meaning` varchar(255) NOT NULL,
  `pronunciation` varchar(100) DEFAULT NULL,
  `type` varchar(50) DEFAULT NULL,
  `example_sentence` text DEFAULT NULL,
  `created_at` timestamp NOT NULL DEFAULT current_timestamp(),
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

--
-- Dumping data for table `vocabularies`
--

INSERT INTO `vocabularies` (`id`, `unit_id`, `word`, `meaning`, `pronunciation`, `type`, `example_sentence`, `created_at`, `updated_at`) VALUES
('v1_1', 1, 'Introduce', 'Giới thiệu', '/ˌɪntrəˈdjuːs/', 'verb', 'Let me introduce myself.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_10', 1, 'Hometown', 'Quê hương', '/ˈhəʊmtaʊn/', 'noun', 'My hometown is Hanoi.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_11', 1, 'Shake hands', 'Bắt tay', '/ʃeɪk hændz/', 'verb', 'They shook hands after the meeting.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_12', 1, 'Stranger', 'Người lạ', '/ˈstreɪndʒə/', 'noun', 'Do not talk to strangers.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_13', 1, 'Language', 'Ngôn ngữ', '/ˈlæŋɡwɪdʒ/', 'noun', 'English is a global language.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_14', 1, 'Spell', 'Đánh vần', '/spel/', 'verb', 'How do you spell your name?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_15', 1, 'See you later', 'Hẹn gặp lại', '/siː juː ˈleɪtə/', 'phrase', 'I have to go. See you later!', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_2', 1, 'Surname', 'Họ', '/ˈsɜːneɪm/', 'noun', 'What is your surname?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_3', 1, 'Nationality', 'Quốc tịch', '/ˌnæʃəˈnæləti/', 'noun', 'What is your nationality?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_4', 1, 'Pleased', 'Hài lòng/Vui mừng', '/pliːzd/', 'adj', 'I am pleased to meet you.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_5', 1, 'Neighbor', 'Hàng xóm', '/ˈneɪbə/', 'noun', 'My neighbor is very friendly.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_6', 1, 'Address', 'Địa chỉ', '/əˈdres/', 'noun', 'Please write down your address.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_7', 1, 'Nickname', 'Biệt danh', '/ˈnɪkneɪm/', 'noun', 'My nickname is Cat.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_8', 1, 'Greet', 'Chào đón', '/ɡriːt/', 'verb', 'He greeted me with a smile.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v1_9', 1, 'Conversation', 'Cuộc trò chuyện', '/ˌkɒnvəˈseɪʃn/', 'noun', 'We had a long conversation.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_1', 2, 'Forecast', 'Dự báo', '/ˈfɔːkɑːst/', 'noun', 'The weather forecast predicts rain.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_10', 2, 'Autumn', 'Mùa thu', '/ˈɔːtəm/', 'noun', 'Leaves fall in autumn.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_11', 2, 'Umbrella', 'Cây dù', '/ʌmˈbrelə/', 'noun', 'Don\'t forget your umbrella.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_12', 2, 'Raincoat', 'Áo mưa', '/ˈreɪnkəʊt/', 'noun', 'Wear a raincoat to stay dry.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_13', 2, 'Climate', 'Khí hậu', '/ˈklaɪmət/', 'noun', 'The climate here is tropical.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_14', 2, 'Freezing', 'Đóng băng/Lạnh cóng', '/ˈfriːzɪŋ/', 'adj', 'It is freezing outside!', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_15', 2, 'Sunny', 'Nắng', '/ˈsʌni/', 'adj', 'It is a sunny day.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_2', 2, 'Humid', 'Ẩm ướt', '/ˈhjuːmɪd/', 'adj', 'It is very humid today.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_3', 2, 'Temperature', 'Nhiệt độ', '/ˈtemprətʃə/', 'noun', 'The temperature is 30 degrees.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_4', 2, 'Stormy', 'Có bão', '/ˈstɔːmi/', 'adj', 'It was a dark and stormy night.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_5', 2, 'Degrees', 'Độ (C/F)', '/dɪˈɡriːz/', 'noun', 'Water boils at 100 degrees.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_6', 2, 'Foggy', 'Có sương mù', '/ˈfɒɡi/', 'adj', 'Be careful driving, it is foggy.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_7', 2, 'Lightning', 'Sấm chớp', '/ˈlaɪtnɪŋ/', 'noun', 'I saw a flash of lightning.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_8', 2, 'Season', 'Mùa', '/ˈsiːzn/', 'noun', 'Summer is my favorite season.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v2_9', 2, 'Spring', 'Mùa xuân', '/sprɪŋ/', 'noun', 'Flowers bloom in spring.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_1', 3, 'Quarter', '15 phút/Một phần tư', '/ˈkwɔːtə/', 'noun', 'It is a quarter past three.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_10', 3, 'Immediately', 'Ngay lập tức', '/ɪˈmiːdiətli/', 'adv', 'Call the ambulance immediately.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_11', 3, 'Duration', 'Khoảng thời gian', '/djuˈreɪʃn/', 'noun', 'The duration of the movie is 2 hours.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_12', 3, 'Punctual', 'Đúng giờ', '/ˈpʌŋktʃuəl/', 'adj', 'Please be punctual for the meeting.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_13', 3, 'Dawn', 'Bình minh', '/dɔːn/', 'noun', 'We woke up at dawn.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_14', 3, 'Dusk', 'Hoàng hôn', '/dʌsk/', 'noun', 'The park closes at dusk.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_15', 3, 'Watch', 'Đồng hồ đeo tay', '/wɒtʃ/', 'noun', 'That is a nice watch.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_2', 3, 'Midnight', 'Nửa đêm', '/ˈmɪdnaɪt/', 'noun', 'He went to bed at midnight.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_3', 3, 'Appointment', 'Cuộc hẹn', '/əˈpɔɪntmənt/', 'noun', 'I have a doctor\'s appointment.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_4', 3, 'Schedule', 'Lịch trình', '/ˈʃedjuːl/', 'noun', 'Check the bus schedule.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_5', 3, 'Recently', 'Gần đây', '/ˈriːsntli/', 'adv', 'Have you seen him recently?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_6', 3, 'Century', 'Thế kỷ', '/ˈsentʃəri/', 'noun', 'We live in the 21st century.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_7', 3, 'Decade', 'Thập kỷ', '/ˈdekeɪd/', 'noun', 'Technology changed a lot this decade.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_8', 3, 'Calendar', 'Lịch', '/ˈkælɪndə/', 'noun', 'Mark the date on the calendar.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v3_9', 3, 'Weekend', 'Cuối tuần', '/ˌwiːkˈend/', 'noun', 'I relax on the weekend.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_1', 4, 'Bargain', 'Mặc cả/Món hời', '/ˈbɑːɡɪn/', 'verb', 'This shirt is a real bargain.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_10', 4, 'Wallet', 'Ví tiền', '/ˈwɒlɪt/', 'noun', 'I lost my wallet.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_11', 4, 'Credit card', 'Thẻ tín dụng', '/ˈkredɪt kɑːd/', 'noun', 'Do you accept credit cards?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_12', 4, 'Size', 'Kích cỡ', '/saɪz/', 'noun', 'What size do you wear?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_13', 4, 'Cheap', 'Rẻ', '/tʃiːp/', 'adj', 'Vegetables are cheap here.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_14', 4, 'Brand', 'Thương hiệu', '/brænd/', 'noun', 'Which brand do you prefer?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_15', 4, 'Purchase', 'Mua hàng', '/ˈpɜːtʃəs/', 'verb', 'Thank you for your purchase.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_2', 4, 'Receipt', 'Hóa đơn', '/rɪˈsiːt/', 'noun', 'Keep your receipt for returns.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_3', 4, 'Customer', 'Khách hàng', '/ˈkʌstəmə/', 'noun', 'The customer is always right.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_4', 4, 'Expensive', 'Đắt tiền', '/ɪkˈspensɪv/', 'adj', 'This car is too expensive.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_5', 4, 'Fitting room', 'Phòng thử đồ', '/ˈfɪtɪŋ ruːm/', 'noun', 'Where is the fitting room?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_6', 4, 'Cashier', 'Thu ngân', '/kæˈʃɪə/', 'noun', 'Pay the cashier at the front.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_7', 4, 'Discount', 'Giảm giá', '/ˈdɪskaʊnt/', 'noun', 'Is there a student discount?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_8', 4, 'Grocery', 'Tạp hóa', '/ˈɡrəʊsəri/', 'noun', 'I am going to the grocery store.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v4_9', 4, 'Refund', 'Hoàn tiền', '/ˈriːfʌnd/', 'noun', 'Can I get a refund?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_1', 5, 'Athlete', 'Vận động viên', '/ˈæθliːt/', 'noun', 'He is a famous athlete.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_10', 5, 'Defeat', 'Đánh bại', '/dɪˈfiːt/', 'verb', 'They admitted defeat.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_11', 5, 'Victory', 'Chiến thắng', '/ˈvɪktəri/', 'noun', 'They celebrated their victory.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_12', 5, 'Opponent', 'Đối thủ', '/əˈpəʊnənt/', 'noun', 'Respect your opponent.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_13', 5, 'Muscle', 'Cơ bắp', '/ˈmʌsl/', 'noun', 'Exercise builds muscle.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_14', 5, 'Jogging', 'Chạy bộ', '/ˈdʒɒɡɪŋ/', 'noun', 'I go jogging every morning.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_15', 5, 'Swimming', 'Bơi lội', '/ˈswɪmɪŋ/', 'noun', 'Swimming is good for your health.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_2', 5, 'Tournament', 'Giải đấu', '/ˈtʊənəmənt/', 'noun', 'Our team won the tournament.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_3', 5, 'Equipment', 'Dụng cụ', '/ɪˈkwɪpmənt/', 'noun', 'You need safety equipment.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_4', 5, 'Score', 'Ghi bàn/Điểm số', '/skɔː/', 'verb/noun', 'What is the final score?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_5', 5, 'Coach', 'Huấn luyện viên', '/kəʊtʃ/', 'noun', 'The coach trained us well.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_6', 5, 'Gymnasium', 'Phòng tập Gym', '/dʒɪmˈneɪziəm/', 'noun', 'We play basketball in the gymnasium.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_7', 5, 'Stadium', 'Sân vận động', '/ˈsteɪdiəm/', 'noun', 'The stadium was full of fans.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_8', 5, 'Referee', 'Trọng tài', '/ˌrefəˈriː/', 'noun', 'The referee blew the whistle.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v5_9', 5, 'Championship', 'Chức vô địch', '/ˈtʃæmpiənʃɪp/', 'noun', 'They are playing for the championship.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_1', 6, 'Colleague', 'Đồng nghiệp', '/ˈkɒliːɡ/', 'noun', 'She is my favorite colleague.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_10', 6, 'Contract', 'Hợp đồng', '/ˈkɒntrækt/', 'noun', 'Please sign the contract.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_11', 6, 'Recruit', 'Tuyển dụng', '/rɪˈkruːt/', 'verb', 'The company wants to recruit more staff.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_12', 6, 'Retire', 'Nghỉ hưu', '/rɪˈtaɪə/', 'verb', 'My father will retire next year.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_13', 6, 'Meeting', 'Cuộc họp', '/ˈmiːtɪŋ/', 'noun', 'We have a staff meeting at 9 AM.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_14', 6, 'Career', 'Sự nghiệp', '/kəˈrɪə/', 'noun', 'She wants a career in medicine.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_15', 6, 'Applicant', 'Ứng viên', '/ˈæplɪkənt/', 'noun', 'There were many applicants for the job.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_2', 6, 'Salary', 'Tiền lương', '/ˈsæləri/', 'noun', 'He receives a high salary.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_3', 6, 'Interview', 'Phỏng vấn', '/ˈɪntəvjuː/', 'noun', 'Good luck with your job interview.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_4', 6, 'Experience', 'Kinh nghiệm', '/ɪkˈspɪəriəns/', 'noun', 'Do you have any experience?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_5', 6, 'Resign', 'Từ chức', '/rɪˈzaɪn/', 'verb', 'He decided to resign.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_6', 6, 'Promotion', 'Thăng chức', '/prəˈməʊʃn/', 'noun', 'She got a promotion last week.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_7', 6, 'Employee', 'Nhân viên', '/ɪmˈplɔɪiː/', 'noun', 'He is a hard-working employee.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_8', 6, 'Employer', 'Ông chủ/Người thuê', '/ɪmˈplɔɪə/', 'noun', 'The employer hires new staff.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v6_9', 6, 'Deadline', 'Hạn chót', '/ˈdedlaɪn/', 'noun', 'The deadline is tomorrow.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_1', 7, 'Routine', 'Thói quen', '/ruːˈtiːn/', 'noun', 'My morning routine includes coffee.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_10', 7, 'Wake up', 'Thức dậy', '/weɪk ʌp/', 'verb', 'I wake up at 6 AM.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_11', 7, 'Brush', 'Chải (tóc/răng)', '/brʌʃ/', 'verb', 'Brush your teeth twice a day.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_12', 7, 'Nap', 'Giấc ngủ trưa', '/næp/', 'noun', 'Babies need a nap in the afternoon.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_13', 7, 'Feed', 'Cho ăn', '/fiːd/', 'verb', 'Don\'t forget to feed the cat.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_14', 7, 'Shower', 'Tắm vòi sen', '/ˈʃaʊə/', 'verb/noun', 'I take a shower every morning.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_15', 7, 'Garbage', 'Rác thải', '/ˈɡɑːbɪdʒ/', 'noun', 'Please take out the garbage.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_2', 7, 'Commute', 'Đi làm/Đi lại', '/kəˈmjuːt/', 'verb', 'His commute takes one hour.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_3', 7, 'Leisure', 'Thời gian rảnh', '/ˈleʒə/', 'noun', 'I read books in my leisure time.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_4', 7, 'Prepare', 'Chuẩn bị', '/prɪˈpeə/', 'verb', 'Let\'s prepare dinner.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_5', 7, 'Housework', 'Việc nhà', '/ˈhaʊswɜːk/', 'noun', 'I hate doing housework.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_6', 7, 'Laundry', 'Giặt ủi', '/ˈlɔːndri/', 'noun', 'I do laundry on Sundays.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_7', 7, 'Sweep', 'Quét (nhà)', '/swiːp/', 'verb', 'Please sweep the floor.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_8', 7, 'Organize', 'Sắp xếp', '/ˈɔːɡənaɪz/', 'verb', 'I need to organize my desk.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v7_9', 7, 'Relax', 'Thư giãn', '/rɪˈlæks/', 'verb', 'Just relax and enjoy the music.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_1', 8, 'Assignment', 'Bài tập được giao', '/əˈsaɪnmənt/', 'noun', 'Have you finished your assignment?', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_10', 8, 'Semester', 'Học kỳ', '/sɪˈmestə/', 'noun', 'The spring semester starts in January.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_11', 8, 'Library', 'Thư viện', '/ˈlaɪbrəri/', 'noun', 'Silence is required in the library.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_12', 8, 'Exam', 'Kỳ thi', '/ɪɡˈzæm/', 'noun', 'I am studying for the final exam.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_13', 8, 'Classmate', 'Bạn cùng lớp', '/ˈklɑːsmeɪt/', 'noun', 'He is my classmate.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_14', 8, 'Textbook', 'Sách giáo khoa', '/ˈtekstbʊk/', 'noun', 'Open your textbook to page 10.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_15', 8, 'Absent', 'Vắng mặt', '/ˈæbsənt/', 'adj', 'She was absent from school today.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_2', 8, 'Knowledge', 'Kiến thức', '/ˈnɒlɪdʒ/', 'noun', 'Reading increases your knowledge.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_3', 8, 'Graduate', 'Tốt nghiệp', '/ˈɡrædʒuət/', 'verb', 'She will graduate next year.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_4', 8, 'Lecture', 'Bài giảng', '/ˈlektʃə/', 'noun', 'The professor gave an interesting lecture.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_5', 8, 'Improve', 'Cải thiện', '/ɪmˈpruːv/', 'verb', 'I want to improve my English.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_6', 8, 'Scholarship', 'Học bổng', '/ˈskɒləʃɪp/', 'noun', 'He won a full scholarship.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_7', 8, 'Uniform', 'Đồng phục', '/ˈjuːnɪfɔːm/', 'noun', 'Students must wear a uniform.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_8', 8, 'Subject', 'Môn học', '/ˈsʌbdʒɪkt/', 'noun', 'Math is my favorite subject.', '2026-04-21 05:59:23', '2026-04-21 05:59:23'),
('v8_9', 8, 'Principal', 'Hiệu trưởng', '/ˈprɪnsəpl/', 'noun', 'The principal spoke to the students.', '2026-04-21 05:59:23', '2026-04-21 05:59:23');

--
-- Indexes for dumped tables
--

--
-- Indexes for table `admin_users`
--
ALTER TABLE `admin_users`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `username` (`username`);

--
-- Indexes for table `learning_stats`
--
ALTER TABLE `learning_stats`
  ADD PRIMARY KEY (`id`);

--
-- Indexes for table `questions`
--
ALTER TABLE `questions`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_unit_id` (`unit_id`);

--
-- Indexes for table `topics`
--
ALTER TABLE `topics`
  ADD PRIMARY KEY (`id`);

--
-- Indexes for table `vocabularies`
--
ALTER TABLE `vocabularies`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_unit_id` (`unit_id`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `admin_users`
--
ALTER TABLE `admin_users`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=2;

--
-- AUTO_INCREMENT for table `learning_stats`
--
ALTER TABLE `learning_stats`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `questions`
--
ALTER TABLE `questions`
  ADD CONSTRAINT `questions_ibfk_1` FOREIGN KEY (`unit_id`) REFERENCES `topics` (`id`) ON DELETE CASCADE ON UPDATE CASCADE;

--
-- Constraints for table `vocabularies`
--
ALTER TABLE `vocabularies`
  ADD CONSTRAINT `vocabularies_ibfk_1` FOREIGN KEY (`unit_id`) REFERENCES `topics` (`id`) ON DELETE CASCADE ON UPDATE CASCADE;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
