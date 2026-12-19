import 'package:arise_and_shine/components/network_image_with_loader.dart';
import 'package:arise_and_shine/constants/constants.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

DateTime? _announcementDate(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  return null;
}

String _announcementDateLabel(dynamic value) {
  final date = _announcementDate(value);
  return date == null ? '' : DateFormat('d MMM yyyy').format(date);
}

bool _isVisibleAnnouncement(Map<String, dynamic> data) {
  if (data['status'] != 'published') return false;
  final expiresAt = _announcementDate(data['expiresAt']);
  return expiresAt == null || expiresAt.isAfter(DateTime.now());
}

List<QueryDocumentSnapshot<Map<String, dynamic>>> _sortAnnouncements(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
) {
  final visible = documents.where((document) {
    return _isVisibleAnnouncement(document.data());
  }).toList();

  visible.sort((a, b) {
    final aPinned = a.data()['pinned'] == true;
    final bPinned = b.data()['pinned'] == true;
    if (aPinned != bPinned) return aPinned ? -1 : 1;

    final aDate = _announcementDate(a.data()['publishedAt']) ??
        _announcementDate(a.data()['createdAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final bDate = _announcementDate(b.data()['publishedAt']) ??
        _announcementDate(b.data()['createdAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    return bDate.compareTo(aDate);
  });

  return visible;
}

class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Announcements'),
        centerTitle: true,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('announcements')
            .orderBy('publishedAt', descending: true)
            .limit(50)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load announcements.'));
          }

          final documents = _sortAnnouncements(snapshot.data?.docs ?? []);
          if (documents.isEmpty) {
            return RefreshIndicator(
              onRefresh: () async {},
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 180),
                  Center(child: Text('No announcements yet.')),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async {},
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: documents.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (context, index) {
                final document = documents[index];
                return AnnouncementFeedCard(
                  document: document,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AnnouncementDetailScreen(
                        announcementId: document.id,
                        initialData: document.data(),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class AnnouncementFeedCard extends StatelessWidget {
  const AnnouncementFeedCard({
    super.key,
    required this.document,
    required this.onTap,
  });

  final QueryDocumentSnapshot<Map<String, dynamic>> document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final data = document.data();
    final imageUrl = (data['imageUrl'] ?? '').toString().trim();
    final category = (data['category'] ?? 'Ministry update').toString();

    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageUrl.isNotEmpty)
              AspectRatio(
                aspectRatio: 16 / 9,
                child: NetworkImageWithLoader(imageUrl, radius: 0),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        category.toUpperCase(),
                        style: const TextStyle(
                          color: primaryColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _announcementDateLabel(
                          data['publishedAt'] ?? data['createdAt'],
                        ),
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    (data['title'] ?? '').toString(),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    (data['message'] ?? '').toString(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Read more',
                        style: TextStyle(
                          color: primaryColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward, color: primaryColor, size: 17),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AnnouncementDetailScreen extends StatelessWidget {
  const AnnouncementDetailScreen({
    super.key,
    required this.announcementId,
    this.initialData,
  });

  final String announcementId;
  final Map<String, dynamic>? initialData;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Announcement')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('announcements')
            .doc(announcementId)
            .snapshots(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() ?? initialData;
          if (data == null && snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (data == null) {
            return const Center(child: Text('This announcement is no longer available.'));
          }

          final imageUrl = (data['imageUrl'] ?? '').toString().trim();
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (imageUrl.isNotEmpty)
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: NetworkImageWithLoader(imageUrl, radius: 16),
                  ),
                if (imageUrl.isNotEmpty) const SizedBox(height: 20),
                Text(
                  (data['category'] ?? 'Ministry update').toString().toUpperCase(),
                  style: const TextStyle(
                    color: primaryColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  (data['title'] ?? '').toString(),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _announcementDateLabel(
                    data['publishedAt'] ?? data['createdAt'],
                  ),
                  style: TextStyle(color: Colors.grey.shade600),
                ),
                const SizedBox(height: 20),
                Text(
                  (data['message'] ?? '').toString(),
                  style: const TextStyle(fontSize: 16, height: 1.6),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
