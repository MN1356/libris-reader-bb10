import bb.cascades 1.3
import bb.system 1.2

Page {
    id: highlightPage

    actionBarVisibility: ChromeVisibility.Visible

    titleBar: TitleBar {
        kind: TitleBarKind.FreeForm
        appearance: TitleBarAppearance.Plain
        kindProperties: FreeFormTitleBarKindProperties {
            expandableArea {
                indicatorVisibility: TitleBarExpandableAreaIndicatorVisibility.Hidden
            }
            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                leftPadding: bookManager.dp(16)
                rightPadding: bookManager.dp(8)
                background: Color.create(bookManager.uiCard)
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                Label {
                    verticalAlignment: VerticalAlignment.Center
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    text: qsTr("Dấu Trang & Ghi Chú") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.TitleText
                    textStyle.fontWeight: FontWeight.W500
                    textStyle.color: Color.create(bookManager.uiInk)
                    autoSize.maxLineCount: 1
                }

                Container {
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: bookManager.dp(56)
                    preferredHeight: bookManager.dp(54)
                    focusPolicy: FocusPolicy.Touch
                    layout: DockLayout {}
                    gestureHandlers: [
                        TapHandler {
                            onTapped: {
                                mainHighlightView.toggleSearch();
                            }
                        }
                    ]
                    ImageView {
                        accessibility.name: (mainHighlightView.isSearching ? qsTr("Đóng") : qsTr("Tìm")) + Retranslate.onLanguageChanged
                        horizontalAlignment: HorizontalAlignment.Center
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(34)
                        preferredHeight: bookManager.dp(34)
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: mainHighlightView.isSearching
                                     ? (bookManager.appTheme === "dark" ? "asset:///icons/ic_clear.png" : "asset:///icons/ic_clear_dark.png")
                                     : (bookManager.appTheme === "dark" ? "asset:///icons/ic_search.png" : "asset:///icons/ic_search_dark.png")
                    }
                }
            }
        }
    }

    actions: [
        ActionItem {
            title: (mainHighlightView.showCurrentBookOnly ? qsTr("Tất cả sách") : qsTr("Sách hiện tại")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_filter.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            onTriggered: {
                mainHighlightView.toggleScope();
            }
        },
        ActionItem {
            title: qsTr("Xuất Markdown") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_export.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            onTriggered: {
                mainHighlightView.exportMarkdown();
            }
        },
        ActionItem {
            title: bookManager.isCurrentChapterBookmarked ?
                   (qsTr("Bỏ dấu trang") + Retranslate.onLanguageChanged) :
                   (qsTr("Đánh dấu trang") + Retranslate.onLanguageChanged)
            imageSource: bookManager.isCurrentChapterBookmarked ? "asset:///icons/ic_bookmark_filled.png" : "asset:///icons/ic_bookmark_add.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            enabled: bookManager.currentFilePath !== ""
            onTriggered: {
                bookManager.toggleBookmarkCurrentPosition();
                mainHighlightView.reloadModel();
            }
        },
        ActionItem {
            title: qsTr("Tủ Sách") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_library.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            onTriggered: {
                app.switchToTab("shelf");
            }
        }
    ]

    HighlightView {
        id: mainHighlightView
        showInlineActions: false
        property string _pendingTargetPath: ""
        property string _pendingHlId: ""
        property string _pendingBmId: ""

        function clearPendingJump() {
            _pendingTargetPath = "";
            _pendingHlId = "";
            _pendingBmId = "";
            pendingJumpTimer.stop();
        }

        function handlePendingCrossBookJump() {
            if (_pendingTargetPath === "" || bookManager.currentFilePath !== _pendingTargetPath) {
                return;
            }
            var hl = _pendingHlId;
            var bm = _pendingBmId;
            clearPendingJump();
            if (hl !== "") {
                bookManager.jumpToHighlight(hl);
            } else if (bm !== "") {
                bookManager.jumpToBookmark(bm);
            }
        }

        onJumpToHighlightTriggered: {
            clearPendingJump();
            if (filePath && filePath !== "" && bookManager.currentFilePath !== filePath) {
                _pendingTargetPath = filePath;
                _pendingHlId = highlightId;
                _pendingBmId = "";
                pendingJumpTimer.start();
                app.openBook(filePath);
            } else {
                if (filePath && filePath !== "") {
                    app.openBook(filePath);
                } else {
                    app.switchToTab("reading");
                }
                bookManager.jumpToHighlight(highlightId);
            }
        }

        onJumpToBookmarkTriggered: {
            clearPendingJump();
            if (filePath && filePath !== "" && bookManager.currentFilePath !== filePath) {
                _pendingTargetPath = filePath;
                _pendingHlId = "";
                _pendingBmId = bookmarkId;
                pendingJumpTimer.start();
                app.openBook(filePath);
            } else {
                if (filePath && filePath !== "") {
                    app.openBook(filePath);
                } else {
                    app.switchToTab("reading");
                }
                bookManager.jumpToBookmark(bookmarkId);
            }
        }
    }

    attachedObjects: [
        Timer {
            id: pendingJumpTimer
            interval: 5000
            repeat: false
            onTriggered: mainHighlightView.clearPendingJump()
        }
    ]

    onCreationCompleted: {
        bookManager.currentBookChanged.connect(mainHighlightView.handlePendingCrossBookJump);
        mainHighlightView.showCurrentBookOnly = (bookManager.currentFilePath !== "" && (bookManager.currentBookHighlightCount > 0 || bookManager.currentBookBookmarkCount > 0));
    }

    function reloadHighlights() {
        if (mainHighlightView) {
            mainHighlightView.reloadModel();
        }
    }
}
