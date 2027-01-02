import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:iris/entities/friend/domain/friend.dart';
import 'package:iris/entities/user_rate/domain/user_rate.dart';
import 'package:iris/features/profile/domain/entities/user_list_entry.dart';
import 'package:iris/features/profile/presentation/cubit/user_list_cubit.dart';
import 'package:iris/features/profile/presentation/widgets/user_list_view.dart';
import 'package:iris/shared/widgets/adaptive/adaptive_content_width.dart';
import 'package:iris/shared/widgets/adaptive/framed_app_bar.dart';
import 'package:iris/shared/widgets/adaptive/window_size_class.dart';
import 'package:iris/shared/widgets/page_title.dart';
import 'package:iris/shared/widgets/square_avatar.dart';

/// A friend's list by status, to look at: it needs a `UserListCubit`
/// showing [friend]'s list.
class UserProfilePage extends StatelessWidget {
  const UserProfilePage({
    required this.friend,
    required this.onOpenAnime,
    super.key,
  });

  static const _barAvatarSize = 32.0;

  final Friend friend;
  final ValueChanged<UserListEntry> onOpenAnime;

  @override
  Widget build(BuildContext context) {
    final sizeClass = WindowSizeClass.of(context);
    final cubit = context.read<UserListCubit>();
    final status = context.select<UserListCubit, UserRateStatus>(
      (cubit) => cubit.state.status,
    );
    final barContentWidth = math.min(
      MediaQuery.sizeOf(context).width - sizeClass.pageMargin * 2,
      AdaptiveContentWidth.page,
    );
    final maxMenuWidth = math.max(120.0, (barContentWidth - 48) * 0.68);
    final title = friend.avatarUrl.isEmpty
        ? PageTitle(title: friend.nickname)
        : Row(
            children: [
              SquareAvatar(url: friend.avatarUrl, size: _barAvatarSize),
              const SizedBox(width: 10),
              Expanded(child: PageTitle(title: friend.nickname)),
            ],
          );
    return Scaffold(
      appBar: FramedAppBar(
        title: title,
        trailing: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxMenuWidth),
          child: UserListStatusMenu(status: status, onSelected: cubit.select),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: sizeClass.pageMargin),
          child: MaxWidthBox(
            maxWidth: AdaptiveContentWidth.page,
            child: UserListView(showBar: false, onOpen: onOpenAnime),
          ),
        ),
      ),
    );
  }
}
