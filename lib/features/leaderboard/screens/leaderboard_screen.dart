import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hisuesl/core/constants/app_colors.dart';
import 'package:hisuesl/widgets/user_avatar.dart';
import '../services/leaderboard_service.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  final LeaderboardService _leaderboardService = LeaderboardService();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _leaderboardStream =
      _leaderboardService.getLeaderboard();

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          "Bảng Xếp Hạng",
          style: GoogleFonts.dongle(
              fontSize: 32, color: Colors.black, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _leaderboardStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  "Không thể tải bảng xếp hạng. Kiểm tra kết nối hoặc quyền truy cập Firestore.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.dongle(fontSize: 24, color: Colors.grey[700]),
                ),
              ),
            );
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return Center(
              child: Text(
                "Chưa có dữ liệu xếp hạng",
                style: GoogleFonts.dongle(fontSize: 26, color: Colors.grey),
              ),
            );
          }

          final users = snapshot.data!.docs;

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            itemBuilder: (context, index) {
              final userData = users[index].data();
              final String name = userData['name'] ?? 'Người dùng HisuESL';
              final int totalPoints = (userData['totalPoints'] as num?)?.toInt() ?? 0;
              final String? avatarUrl = userData['avatarUrl'] as String?;
              final String? avatarBase64 = userData['avatarBase64'] as String?;

              final bool isMe = currentUser != null && users[index].id == currentUser.uid;
              final String rankTitle = _leaderboardService.getRankTitle(totalPoints);

              Color rankColor = Colors.grey.shade100;
              Color textColor = Colors.black;
              IconData? rankIcon;

              if (index == 0) {
                rankColor = const Color(0xFFFFD700);
                rankIcon = Icons.emoji_events;
              } else if (index == 1) {
                rankColor = const Color(0xFFC0C0C0);
              } else if (index == 2) {
                rankColor = const Color(0xFFCD7F32);
              }

              if (isMe) {
                rankColor = AppColors.primary.withValues(alpha: 0.1);
                textColor = AppColors.primary;
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  color: rankColor,
                  borderRadius: BorderRadius.circular(16),
                  border: isMe ? Border.all(color: AppColors.primary, width: 2) : null,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 35,
                      child: Text(
                        "#${index + 1}",
                        style: GoogleFonts.dongle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: textColor),
                      ),
                    ),
                    UserAvatar(
                      avatarUrl: avatarUrl,
                      avatarBase64: avatarBase64,
                      name: name,
                      radius: 24,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            name,
                            style: GoogleFonts.dongle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                                height: 1.0),
                          ),
                          Text(
                            rankTitle,
                            style: GoogleFonts.dongle(
                                fontSize: 18,
                                color: Colors.grey[700],
                                height: 1.0),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (rankIcon != null)
                          Icon(rankIcon, color: Colors.orange, size: 20),
                        Text(
                          "$totalPoints pts",
                          style: GoogleFonts.dongle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: textColor),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
