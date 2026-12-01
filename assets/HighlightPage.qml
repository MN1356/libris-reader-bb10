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

    Menu.definition: MenuDefinition {
        helpAction: HelpActionItem {
            title: qsTr("Giới Thiệu") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_info.png"
            onTriggered: {
                app.showAbout();
            }
        }
        settingsAction: SettingsActionItem {
            title: qsTr("Cài Đặt") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_settings.png"
            onTriggered: {
                app.openSettings();
            }
        }
        actions: [
            ActionItem {
                title: qsTr("Nhập sách") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_import.png"
                onTriggered: {
                    app.switchToTab("import");
                }
            },
            ActionItem {
                title: qsTr("Trang chủ") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_home.png"
                onTriggered: {
                    app.switchToTab("home");
                }
            },
            ActionItem {
                title: qsTr("Quét lại") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_refresh.png"
                onTriggered: {
                    bookManager.scanLibrary();
                }
            },
            ActionItem {
                title: qsTr("Thoát") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_exit.png"
                onTriggered: {
                    app.promptExit();
                }
            }
        ]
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

        onJumpToHighlightTriggered: {
            if (filePath && filePath !== "") {
                app.openBook(filePath);
            } else {
                app.switchToTab("reading");
            }
            bookManager.jumpToHighlight(highlightId);
        }

        onJumpToBookmarkTriggered: {
            if (filePath && filePath !== "") {
                app.openBook(filePath);
            } else {
                app.switchToTab("reading");
            }
            bookManager.jumpToBookmark(bookmarkId);
        }
    }

    onCreationCompleted: {
        mainHighlightView.showCurrentBookOnly = (bookManager.currentFilePath !== "" && (bookManager.currentBookHighlightCount > 0 || bookManager.currentBookBookmarkCount > 0));
    }

    function reloadHighlights() {
        if (mainHighlightView) {
            mainHighlightView.reloadModel();
        }
    }
}
