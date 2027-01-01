import bb.cascades 1.3

Sheet {
    id: highlightSheet

    signal highlightJumpRequested(string highlightId)
    signal editNoteRequested(string highlightId, string text, string note, string color, string bookTitle)
    property variant _pendingEditNote: null

    Page {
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
                    leftPadding: bookManager.dp(6)
                    rightPadding: bookManager.dp(8)
                    background: Color.create(bookManager.uiCard)
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    Container {
                        verticalAlignment: VerticalAlignment.Fill
                        minWidth: bookManager.dp(68)
                        leftPadding: bookManager.dp(10)
                        rightPadding: bookManager.dp(12)
                        focusPolicy: FocusPolicy.Touch
                        layout: DockLayout {}
                        gestureHandlers: [
                            TapHandler {
                                onTapped: { highlightSheet.close(); }
                            }
                        ]
                        Label {
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            text: qsTr("Đóng") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.BodyText
                            textStyle.color: Color.create(bookManager.uiInk)
                        }
                    }

                    Container {
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: 1
                        preferredHeight: bookManager.dp(30)
                        rightMargin: bookManager.dp(12)
                        background: Color.create(bookManager.uiHairline)
                    }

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
                                onTapped: { readerHighlightView.toggleSearch(); }
                            }
                        ]
                        ImageView {
                            accessibility.name: (readerHighlightView.isSearching ? qsTr("Đóng") : qsTr("Tìm")) + Retranslate.onLanguageChanged
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            preferredWidth: bookManager.dp(34)
                            preferredHeight: bookManager.dp(34)
                            scalingMethod: ScalingMethod.AspectFit
                            imageSource: readerHighlightView.isSearching
                                         ? (bookManager.appTheme === "dark" ? "asset:///icons/ic_clear.png" : "asset:///icons/ic_clear_dark.png")
                                         : (bookManager.appTheme === "dark" ? "asset:///icons/ic_search.png" : "asset:///icons/ic_search_dark.png")
                        }
                    }
                }
            }
        }

        HighlightView {
            id: readerHighlightView
            showCurrentBookOnly: true
            deferEditNoteToHost: true

            onJumpToHighlightTriggered: {
                highlightSheet.close();
                bookManager.jumpToHighlight(highlightId);
                highlightSheet.highlightJumpRequested(highlightId);
            }

            onJumpToBookmarkTriggered: {
                highlightSheet.close();
                bookManager.jumpToBookmark(bookmarkId);
            }

            onEditNoteRequested: {
                highlightSheet._pendingEditNote = {
                    id: highlightId,
                    text: text,
                    note: note,
                    color: color,
                    bookTitle: bookTitle
                };
                highlightSheet.close();
            }
        }
    }

    function cleanup() {
        if (readerHighlightView && typeof readerHighlightView.cleanup === "function") {
            readerHighlightView.cleanup();
        }
    }

    onOpened: {
        if (readerHighlightView) {
            readerHighlightView.reloadIfDirty();
        }
    }

    onClosed: {
        if (_pendingEditNote) {
            var p = _pendingEditNote;
            _pendingEditNote = null;
            highlightSheet.editNoteRequested(p.id, p.text, p.note, p.color, p.bookTitle);
        }
    }
}
