import bb.cascades 1.3
import bb.system 1.2
import "settings"

Page {
    id: importPage

    signal closeRequested()

    actionBarVisibility: ChromeVisibility.Hidden

    titleBar: TitleBar {
        title: qsTr("Nhập Sách") + Retranslate.onLanguageChanged
        appearance: TitleBarAppearance.Plain
        dismissAction: ActionItem {
            title: qsTr("Đóng") + Retranslate.onLanguageChanged
            onTriggered: {
                importPage.closeRequested();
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
                title: qsTr("Trang chủ") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_home.png"
                onTriggered: {
                    app.switchToTab("home");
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
            title: qsTr("Tủ Sách") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_library.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            onTriggered: {
                app.switchToTab("shelf");
            }
        },
        ActionItem {
            title: qsTr("Duyệt thư mục") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_folder.png"
            ActionBar.placement: ActionBarPlacement.OnBar
            onTriggered: {
                app.switchToTab("browser");
            }
        },
        ActionItem {
            title: qsTr("Mở Tệp") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_open_file.png"
            ActionBar.placement: ActionBarPlacement.InOverflow
            shortcuts: [
                Shortcut { key: "O" }
            ]
            onTriggered: {
                app.openFilePicker();
            }
        }
    ]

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

                // =============================================================
                // GROUP 1: NGUỒN NHẬP SÁCH
                // =============================================================
                SectionHeader {
                    title: qsTr("NGUỒN NHẬP SÁCH") + Retranslate.onLanguageChanged
                }

                // Row 1: Truyền sách Wi-Fi
                Container {
                    id: wifiRow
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
                                app.openWifiDrop();
                            }
                        }
                    ]

                    ImageView {
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(32)
                        preferredHeight: bookManager.dp(32)
                        rightMargin: bookManager.dp(14)
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_wifi.png" : "asset:///icons/ic_wifi_dark.png"
                    }

                    Container {
                        verticalAlignment: VerticalAlignment.Center
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        rightMargin: bookManager.dp(8)

                        Label {
                            text: qsTr("Truyền sách Wi-Fi") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.PrimaryText
                            textStyle.color: Color.create(bookManager.uiInk)
                            bottomMargin: 0
                        }

                        Label {
                            topMargin: bookManager.dp(2)
                            multiline: true
                            text: (wifiDropServer.running ? (qsTr("BẬT") + " • " + wifiDropServer.serverUrl) : qsTr("Chạm để bật máy chủ")) + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SubtitleText
                            textStyle.color: wifiDropServer.running ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiMuted)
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

                // Row 2: Kho sách OPDS
                Container {
                    id: opdsRow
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
                                app.openOpds();
                            }
                        }
                    ]

                    ImageView {
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(32)
                        preferredHeight: bookManager.dp(32)
                        rightMargin: bookManager.dp(14)
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_opds.png" : "asset:///icons/ic_opds_dark.png"
                    }

                    Container {
                        verticalAlignment: VerticalAlignment.Center
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        rightMargin: bookManager.dp(8)

                        Label {
                            text: qsTr("Kho sách OPDS") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.PrimaryText
                            textStyle.color: Color.create(bookManager.uiInk)
                            bottomMargin: 0
                        }

                        Label {
                            topMargin: bookManager.dp(2)
                            multiline: true
                            text: qsTr("Tải sách từ thư viện công cộng & Calibre") + Retranslate.onLanguageChanged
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

                // Row 3: Mở Tệp
                Container {
                    id: openRow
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
                                app.openFilePicker();
                            }
                        }
                    ]

                    ImageView {
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(32)
                        preferredHeight: bookManager.dp(32)
                        rightMargin: bookManager.dp(14)
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_open_file.png" : "asset:///icons/ic_open_file_dark.png"
                    }

                    Container {
                        verticalAlignment: VerticalAlignment.Center
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        rightMargin: bookManager.dp(8)

                        Label {
                            text: qsTr("Mở Tệp") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.PrimaryText
                            textStyle.color: Color.create(bookManager.uiInk)
                            bottomMargin: 0
                        }

                        Label {
                            topMargin: bookManager.dp(2)
                            multiline: true
                            text: qsTr("Chọn tệp từ bộ nhớ máy hoặc thẻ SD") + Retranslate.onLanguageChanged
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

                // =============================================================
                // GROUP 2: THƯ VIỆN MÁY
                // =============================================================
                SectionHeader {
                    topMargin: bookManager.dp(8)
                    title: qsTr("THƯ VIỆN MÁY") + Retranslate.onLanguageChanged
                }

                // Row 4: Đồng bộ & Quét thư viện
                Container {
                    id: rescanRow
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
                                bookManager.scanLibrary();
                                importToast.body = qsTr("Đang nạp và quét thư viện sách...") + Retranslate.onLanguageChanged;
                                importToast.show();
                            }
                        }
                    ]

                    ImageView {
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(32)
                        preferredHeight: bookManager.dp(32)
                        rightMargin: bookManager.dp(14)
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_refresh.png" : "asset:///icons/ic_refresh_dark.png"
                    }

                    Container {
                        verticalAlignment: VerticalAlignment.Center
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        rightMargin: bookManager.dp(8)

                        Label {
                            text: qsTr("Đồng bộ & Quét thư viện") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.PrimaryText
                            textStyle.color: Color.create(bookManager.uiInk)
                            bottomMargin: 0
                        }

                        Label {
                            topMargin: bookManager.dp(2)
                            multiline: true
                            text: ((bookManager.isScanning && bookManager.scanStatusText !== "") ? bookManager.scanStatusText : (bookManager.totalScannedBooks + " " + (bookManager.language === "en" ? (bookManager.totalScannedBooks === 1 ? "book" : "books") : qsTr("cuốn")) + " • " + qsTr("Đã sẵn sàng"))) + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SubtitleText
                            textStyle.color: bookManager.isScanning ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiMuted)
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
            }
        }
    }

    attachedObjects: [
        SystemToast {
            id: importToast
            body: ""
        }
    ]
}
