import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/models/model_video.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/widgets.dart' show Curves, WidgetsBinding;

class RcmdController extends CommonListController with RefreshImplMixin {
  /// 内存上限保护：最多保留 300 条推荐视频
  static const int maxItems = 300;

  late bool enableSaveLastData = Pref.enableSaveLastData;

  /// 可在设置页切换后立即生效，无需重启
  RcmdSource rcmdSource = Pref.rcmdSource;

  int? _lastRefreshAt;
  int? get lastRefreshAt => _lastRefreshAt;
  set lastRefreshAt(int? value) {
    _lastRefreshAt = value;
    if (value == null) {
      lastSeenAnchorKey = null;
    }
  }

  /// 记录“刚刚看到这里”分割线的锚点（优先 bvid，回退 aid）
  String? lastSeenAnchorKey;

  late bool savedRcmdTip = Pref.savedRcmdTip;

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    page = 0;
    queryData();
  }

  String _itemKey(dynamic item) {
    if (item is BaseVideoItemModel) {
      final bvid = item.bvid;
      if (bvid != null && bvid.isNotEmpty) return bvid;
      final aid = item.aid;
      if (aid != null) return 'av$aid';
    }
    return '';
  }

  /// 根据锚点或索引计算新旧内容分割位置；<= 0 表示不显示分割条
  int resolveSplitIndex(List<dynamic> items) {
    if (!savedRcmdTip) return -1;
    if (lastSeenAnchorKey != null) {
      final idx = items.indexWhere((e) => _itemKey(e) == lastSeenAnchorKey);
      if (idx > 0) return idx;
    }
    final idx = _lastRefreshAt;
    if (idx != null && idx > 0 && idx < items.length) {
      return idx;
    }
    return -1;
  }

  @override
  Future<LoadingState> customGetData() {
    return switch (rcmdSource) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
    };
  }

  @override
  bool handleError(String? errMsg) {
    return enableSaveLastData;
  }

  @override
  void handleListResponse(List dataList) {
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          // 1. 建立当前已有视频的 bvid / aid 集合，用于去重
          final existingKeys = <String>{};
          for (final item in response) {
            final key = _itemKey(item);
            if (key.isNotEmpty) existingKeys.add(key);
          }

          // 2. 过滤掉新请求中与现有列表重复（或本批重复）的视频
          final seenNewKeys = <String>{};
          final uniqueNewItems = <dynamic>[];
          for (final item in dataList) {
            final key = _itemKey(item);
            if (key.isEmpty) {
              uniqueNewItems.add(item);
            } else if (!existingKeys.contains(key) && seenNewKeys.add(key)) {
              uniqueNewItems.add(item);
            }
          }

          // 3. 记录锚点并将新内容插入顶部，老内容顺延到下方
          if (uniqueNewItems.isNotEmpty) {
            if (savedRcmdTip) {
              final anchorKey = _itemKey(response.first);
              lastSeenAnchorKey = anchorKey.isNotEmpty ? anchorKey : null;
              _lastRefreshAt = uniqueNewItems.length;
            } else {
              lastSeenAnchorKey = null;
              _lastRefreshAt = null;
            }
            dataList
              ..clear()
              ..addAll(uniqueNewItems)
              ..addAll(response);
          } else {
            dataList
              ..clear()
              ..addAll(response);
          }

          // 4. 超出 300 条上限时仅裁剪最底部的老内容
          if (dataList.length > maxItems) {
            dataList.removeRange(maxItems, dataList.length);
            if (_lastRefreshAt != null && _lastRefreshAt! >= dataList.length) {
              _lastRefreshAt = null;
              lastSeenAnchorKey = null;
            }
          }
          return;
        }
      }
    }

    if (page == 0 && dataList.length > maxItems) {
      dataList.removeRange(maxItems, dataList.length);
    }
  }

  @override
  Future<void> onRefresh() async {
    page = 0;
    isEnd = false;
    await queryData();
    if (scrollController.hasClients && scrollController.offset > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scrollController.hasClients && scrollController.offset > 0) {
          scrollController.animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Future<void> onReload() {
    lastSeenAnchorKey = null;
    _lastRefreshAt = null;
    return super.onReload();
  }

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }
}
