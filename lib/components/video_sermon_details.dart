import 'package:arise_and_shine/components/video_list.dart';
import 'package:arise_and_shine/constants/constants.dart';
import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class VideoSermonDetails extends StatefulWidget {
  final dynamic videoData;
  final List<dynamic> videos;
  const VideoSermonDetails(
      {super.key, required this.videoData, required this.videos});

  @override
  State<VideoSermonDetails> createState() => _VideoSermonDetailsState();
}

class _VideoSermonDetailsState extends State<VideoSermonDetails> {
  late YoutubePlayerController _youtubeController;

  @override
  void initState() {
    super.initState();

    WakelockPlus.enable();

    final rawId = widget.videoData['link'] ?? widget.videoData['videoId'] ?? '';
    final videoId = YoutubePlayerController.convertUrlToId(rawId.toString()) ??
        rawId.toString();

    _youtubeController = YoutubePlayerController.fromVideoId(
      videoId: videoId,
      autoPlay: false,
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: true,
        mute: false,
      ),
    );
  }

  @override
  void dispose() {
    _youtubeController.close();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.videoData['title'],
          style: const TextStyle(overflow: TextOverflow.ellipsis),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            YoutubePlayer(controller: _youtubeController),
            10.heightBox,
            Expanded(
              child: VideoList(
                videoTitleToEliminate: widget.videoData['title'],
                videos: widget.videos,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
