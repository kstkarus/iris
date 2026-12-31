import 'package:iris/features/online_sources/data/models/video_link_dto.dart';
import 'package:iris/features/online_sources/domain/entities/online_stream.dart';

OnlineStream mapVideoLink(VideoLinkDto link, {String source = ''}) =>
    OnlineStream(
      url: link.url,
      quality: link.quality,
      subtitleUrl: link.subtitleUrl,
      source: source,
      httpHeaders: link.httpHeaders,
      format: switch (link.kind) {
        VideoLinkKind.hls => OnlineStreamFormat.hls,
        VideoLinkKind.dash => OnlineStreamFormat.dash,
        VideoLinkKind.mp4 => OnlineStreamFormat.mp4,
      },
    );
