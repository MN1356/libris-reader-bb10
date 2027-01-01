import bb.cascades 1.3
import "settings"

Sheet {
    id: settingsSheet

    NavigationPane {
        id: settingsNavPane

        onPopTransitionEnded: {
            if (page && page !== mainSettingsPage) {
                if (typeof page.cleanup === "function") {
                    page.cleanup();
                }
                page.destroy();
            }
        }

        Page {
            id: mainSettingsPage

            titleBar: TitleBar {
                title: qsTr("Cài Đặt") + Retranslate.onLanguageChanged
                appearance: TitleBarAppearance.Plain
                dismissAction: ActionItem {
                    title: qsTr("Đóng") + Retranslate.onLanguageChanged
                    onTriggered: {
                        settingsSheet.close();
                    }
                }
            }

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: Color.create(bookManager.uiBg)

                ScrollView {
                    scrollRole: ScrollRole.Main
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Fill
                    scrollViewProperties.overScrollEffectMode: OverScrollEffectMode.None
                    attachedObjects: [
                        LayoutUpdateHandler {
                            onLayoutFrameChanged: {
                                if (layoutFrame.height > 0) scrollContentContainer.minHeight = layoutFrame.height;
                            }
                        }
                    ]

                    Container {
                        id: scrollContentContainer
                        horizontalAlignment: HorizontalAlignment.Fill
                        background: Color.create(bookManager.uiBg)
                        bottomPadding: bookManager.dp(28)

                        // =========================================================
                        // GROUP 1: TRẢI NGHIỆM ĐỌC
                        // =========================================================
                        SectionHeader {
                            title: qsTr("TRẢI NGHIỆM ĐỌC") + Retranslate.onLanguageChanged
                        }

                        // Row 1: Hiển thị (Appearance & Display)
                        Container {
                            id: rowDisplay
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("display"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_theme.png" : "asset:///icons/ic_theme_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Hiển thị") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: ((bookManager.appTheme === "dark" ? qsTr("Tối") : qsTr("Sáng")) + " • " + bookManager.currentFontDisplayName + " " + bookManager.fontSize + " px") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            preferredHeight: 1
                            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                        }

                        // Row 2: Thao tác đọc
                        Container {
                            id: rowReading
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("reading"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_reading.png" : "asset:///icons/ic_reading_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Thao tác đọc") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: ((bookManager.readingMode === "scroll" ? qsTr("Liên tục") : qsTr("Lật trang")) + " • " + (bookManager.columnLayout === "double" ? qsTr("2 cột") : qsTr("1 cột"))) + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            preferredHeight: 1
                            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                        }

                        // Row 3: Chân trang
                        Container {
                            id: rowFooter
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("footer"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_chart.png" : "asset:///icons/ic_chart_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Chân trang") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: qsTr("Tên chương, tiến độ, pin & đồng hồ") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        // =========================================================
                        // GROUP 2: TÍNH NĂNG & KHO SÁCH
                        // =========================================================
                        SectionHeader {
                            topMargin: bookManager.dp(8)
                            title: qsTr("TÍNH NĂNG & KHO SÁCH") + Retranslate.onLanguageChanged
                        }

                        // Row 4: Đọc sách (TTS)
                        Container {
                            id: rowTts
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("tts"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_tts.png" : "asset:///icons/ic_tts_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Đọc sách (TTS)") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: (ttsManager.voiceDisplayName + " • " + Number(ttsManager.speed).toFixed(1) + "x") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            preferredHeight: 1
                            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                        }

                        // Row 5: Tủ sách
                        Container {
                            id: rowLibrary
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("library"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_library.png" : "asset:///icons/ic_library_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Tủ sách") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: ((bookManager.libraryViewMode === "mosaic" ? qsTr("Dạng lưới") : qsTr("Danh sách")) + " • " + bookManager.totalScannedBooks + " " + (bookManager.language === "en" ? (bookManager.totalScannedBooks === 1 ? "book" : "books") : qsTr("cuốn"))) + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        // =========================================================
                        // GROUP 3: ỨNG DỤNG
                        // =========================================================
                        SectionHeader {
                            topMargin: bookManager.dp(8)
                            title: qsTr("ỨNG DỤNG") + Retranslate.onLanguageChanged
                        }

                        // Row 5B: Báo lỗi & Góp ý
                        Container {
                            id: rowBugReport
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("bugreport"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_export.png" : "asset:///icons/ic_export_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Báo lỗi & Góp ý") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: qsTr("Gửi email tới nhatlm0910@gmail.com (log tùy chọn)") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            preferredHeight: 1
                            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                        }

                        // Row 5.5: Cập nhật ứng dụng (GitHub)
                        Container {
                            id: rowUpdate
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("update"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_download.png" : "asset:///icons/ic_download_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Cập nhật ứng dụng") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: (bookManager.updateAvailable ? (qsTr("Có bản mới: ") + bookManager.updateLatestVersion) : ("v" + bookManager.appVersion + " • GitHub Releases")) + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: bookManager.updateAvailable ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            preferredHeight: 1
                            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                        }

                        // Row 6: Giới thiệu
                        Container {
                            id: rowAbout
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler { onTapped: { settingsSheet.openCategory("about"); } }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_info.png" : "asset:///icons/ic_info_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Giới thiệu") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: qsTr("Phiên bản Libris & hướng dẫn") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                opacity: 0.45
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_next.png" : "asset:///icons/ic_next_dark.png"
                            }
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            preferredHeight: 1
                            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                        }

                        // Row 7: Thoát
                        Container {
                            id: rowExit
                            property bool pressed: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            background: pressed ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                            leftPadding: bookManager.dp(16)
                            rightPadding: bookManager.dp(16)
                            topPadding: bookManager.dp(12)
                            bottomPadding: bookManager.dp(12)
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            onTouch: {
                                if (event.touchType === TouchType.Down) pressed = true;
                                else if (event.touchType === TouchType.Up || event.touchType === TouchType.Cancel) pressed = false;
                            }
                            gestureHandlers: [
                                TapHandler {
                                    onTapped: {
                                        settingsSheet.close();
                                        app.promptExit();
                                    }
                                }
                            ]

                            ImageView {
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(32)
                                preferredHeight: bookManager.dp(32)
                                rightMargin: bookManager.dp(14)
                                scalingMethod: ScalingMethod.AspectFit
                                imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_exit.png" : "asset:///icons/ic_exit_dark.png"
                            }
                            Container {
                                verticalAlignment: VerticalAlignment.Center
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                rightMargin: bookManager.dp(8)
                                Label {
                                    text: qsTr("Thoát") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.PrimaryText
                                    textStyle.color: Color.create(bookManager.uiInk)
                                    bottomMargin: 0
                                }
                                Label {
                                    topMargin: bookManager.dp(2)
                                    multiline: true
                                    text: qsTr("Đóng ứng dụng Libris") + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SubtitleText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    attachedObjects: [
        ComponentDefinition {
            id: displayPageDef
            source: "asset:///settings/DisplaySettingsPage.qml"
        },
        ComponentDefinition {
            id: readingPageDef
            source: "asset:///settings/ReadingSettingsPage.qml"
        },
        ComponentDefinition {
            id: footerPageDef
            source: "asset:///settings/FooterSettingsPage.qml"
        },
        ComponentDefinition {
            id: ttsPageDef
            source: "asset:///settings/TtsSettingsPage.qml"
        },
        ComponentDefinition {
            id: libraryPageDef
            source: "asset:///settings/LibrarySettingsPage.qml"
        },
        ComponentDefinition {
            id: aboutPageDef
            source: "asset:///settings/AboutSettingsPage.qml"
        },
        ComponentDefinition {
            id: bugReportPageDef
            source: "asset:///settings/BugReportSettingsPage.qml"
        },
        ComponentDefinition {
            id: updatePageDef
            source: "asset:///settings/UpdateSettingsPage.qml"
        }
    ]

    function openToTts() {
        settingsSheet.open();
        openCategory("tts");
    }

    function openCategory(cat) {
        var def = null;
        if (cat === "display") def = displayPageDef;
        else if (cat === "reading") def = readingPageDef;
        else if (cat === "footer") def = footerPageDef;
        else if (cat === "tts") def = ttsPageDef;
        else if (cat === "library") def = libraryPageDef;
        else if (cat === "about") def = aboutPageDef;
        else if (cat === "bugreport") def = bugReportPageDef;
        else if (cat === "update") def = updatePageDef;

        if (def) {
            var page = def.createObject(settingsNavPane);
            if (page) {
                if (page.backRequested) {
                    page.backRequested.connect(function() {
                        settingsNavPane.pop();
                    });
                }
                settingsNavPane.push(page);
            }
        }
    }

    function cleanup() {
        if (settingsNavPane && settingsNavPane.top && settingsNavPane.top !== mainSettingsPage) {
            if (typeof settingsNavPane.top.cleanup === "function") {
                settingsNavPane.top.cleanup();
            }
        }
    }

    onClosed: {
        cleanup();
        var guard = 0;
        while (settingsNavPane.top && settingsNavPane.top !== mainSettingsPage && guard++ < 8) {
            settingsNavPane.pop();
        }
    }
}
