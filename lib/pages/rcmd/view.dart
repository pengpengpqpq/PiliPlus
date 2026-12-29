import 'package:PiliPlus/common/skeleton/video_card_v.dart';
import 'package:PiliPlus/common/sliver_single_child_delegate.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/video_card/video_card_v.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final controller = Get.put(RcmdController());

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colorScheme = ColorScheme.of(context);
    final child = Container(
      clipBehavior: .hardEdge,
      margin: const .symmetric(horizontal: Style.safeSpace),
      decoration: const BoxDecoration(borderRadius: Style.mdRadius),
      child: refreshIndicator(
        key: controller.refreshKey,
        onRefresh: controller.onRefresh,
        child: CustomScrollView(
          controller: controller.scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const .only(top: Style.cardSpace, bottom: 100),
              sliver: Obx(
                () => _buildBody(colorScheme, controller.loadingState.value),
              ),
            ),
          ],
        ),
      ),
    );
    if (PlatformUtils.isDesktop && Pref.showRefreshFAB) {
      return ScaffoldLayout(
        body: child,
        fab: Padding(
          padding: const .only(
            right: kFloatingActionButtonMargin,
            bottom: 80 + kFloatingActionButtonMargin,
          ),
          child: FloatingActionButton(
            tooltip: '刷新',
            onPressed: controller.toTopAndRefresh,
            backgroundColor: colorScheme.secondaryContainer,
            foregroundColor: colorScheme.onSecondaryContainer,
            child: const Icon(Icons.refresh),
          ),
        ),
      );
    }
    return child;
  }

  late final gridDelegate = SliverGridDelegateWithExtentAndRatio(
    mainAxisSpacing: Style.cardSpace,
    crossAxisSpacing: Style.cardSpace,
    maxCrossAxisExtent: Pref.recommendCardWidth,
    childAspectRatio: Style.aspectRatio,
    mainAxisExtent: MediaQuery.textScalerOf(context).scale(90),
  );

  Widget _buildBody(
    ColorScheme colorScheme,
    LoadingState<List<dynamic>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => _buildSkeleton,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? _buildFeedSliver(colorScheme, response)
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _buildVideoCard(List<dynamic> response, int actualIndex) {
    if (actualIndex == response.length - 1) {
      controller.onLoadMore();
    }
    return VideoCardV(
      videoItem: response[actualIndex],
      onRemove: () {
        if (controller.lastRefreshAt != null &&
            actualIndex < controller.lastRefreshAt!) {
          controller.lastRefreshAt = controller.lastRefreshAt! - 1;
        }
        controller.loadingState
          ..value.data!.removeAt(actualIndex)
          ..refresh();
      },
    );
  }

  Widget _buildFeedSliver(ColorScheme colorScheme, List<dynamic> response) {
    final splitIndex = controller.resolveSplitIndex(response);
    if (splitIndex <= 0 || splitIndex >= response.length) {
      return SliverGrid.builder(
        gridDelegate: gridDelegate,
        itemBuilder: (context, index) => _buildVideoCard(response, index),
        itemCount: response.length,
      );
    }

    final oldCount = response.length - splitIndex;
    return SliverMainAxisGroup(
      slivers: [
        SliverGrid.builder(
          gridDelegate: gridDelegate,
          itemBuilder: (context, index) => _buildVideoCard(response, index),
          itemCount: splitIndex,
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const .symmetric(vertical: 10),
            child: Material(
              color: colorScheme.secondaryContainer.withValues(alpha: 0.45),
              borderRadius: Style.mdRadius,
              clipBehavior: .hardEdge,
              child: InkWell(
                onTap: () => controller
                  ..animateToTop()
                  ..showRefresh(),
                child: Padding(
                  padding: const .symmetric(vertical: 10, horizontal: 12),
                  child: Center(
                    child: Text(
                      '刚刚看到这里，点击刷新（已保留 $oldCount 条历史推荐）',
                      textAlign: .center,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        SliverGrid.builder(
          gridDelegate: gridDelegate,
          itemBuilder: (context, index) =>
              _buildVideoCard(response, splitIndex + index),
          itemCount: oldCount,
        ),
      ],
    );
  }

  Widget get _buildSkeleton => SliverGrid(
    gridDelegate: gridDelegate,
    delegate: const SliverSingleChildDelegate(
      count: 10,
      child: VideoCardVSkeleton(),
    ),
  );
}
