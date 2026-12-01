import bb.cascades 1.3

Page {
    id: readingSettingsPage

    signal backRequested()

    property bool isSyncing: false
    property string syncedReadingMode: bookManager.readingMode
    property string syncedColumnLayout: bookManager.columnLayout

    function syncDropDowns() {
        if (!modeDropDown || !optModePaged || !optModeScroll || !columnDropDown || !optColSingle || !optColDouble) {
            return;
        }
        isSyncing = true;
        modeDropDown.setSelectedOption(bookManager.readingMode === "scroll" ? optModeScroll : optModePaged);
        columnDropDown.setSelectedOption(bookManager.columnLayout === "double" ? optColDouble : optColSingle);
        isSyncing = false;
    }

    onCreationCompleted: {
        syncDropDowns();
    }

    onSyncedReadingModeChanged: {
        syncDropDowns();
    }

    onSyncedColumnLayoutChanged: {
        syncDropDowns();
    }

    titleBar: TitleBar {
        title: qsTr("Thao tác đọc") + Retranslate.onLanguageChanged
        appearance: TitleBarAppearance.Plain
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
                bottomPadding: bookManager.dp(32)

                // Section 1: Chế độ đọc
                SectionHeader {
                    title: qsTr("CHẾ ĐỘ ĐỌC") + Retranslate.onLanguageChanged
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(10)
                    bottomPadding: bookManager.dp(16)
                    leftPadding: bookManager.dp(16)
                    rightPadding: bookManager.dp(16)

                    DropDown {
                        id: modeDropDown
                        title: qsTr("Chuyển trang") + Retranslate.onLanguageChanged

                        Option {
                            id: optModePaged
                            text: qsTr("Lật trang") + Retranslate.onLanguageChanged
                            imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_page.png" : "asset:///icons/ic_page_dark.png"
                            value: "paged"
                            selected: bookManager.readingMode === "paged"
                        }
                        Option {
                            id: optModeScroll
                            text: qsTr("Liên tục") + Retranslate.onLanguageChanged
                            imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_scroll.png" : "asset:///icons/ic_scroll_dark.png"
                            value: "scroll"
                            selected: bookManager.readingMode === "scroll"
                        }

                        onSelectedValueChanged: {
                            if (!readingSettingsPage.isSyncing && selectedValue && selectedValue !== bookManager.readingMode) {
                                bookManager.setReadingMode(selectedValue);
                            }
                        }
                    }

                    DropDown {
                        id: columnDropDown
                        topMargin: bookManager.dp(12)
                        title: qsTr("Bố cục cột") + Retranslate.onLanguageChanged

                        Option {
                            id: optColSingle
                            text: qsTr("1 cột") + Retranslate.onLanguageChanged
                            value: "single"
                            selected: bookManager.columnLayout !== "double"
                        }
                        Option {
                            id: optColDouble
                            text: qsTr("2 cột") + Retranslate.onLanguageChanged
                            value: "double"
                            selected: bookManager.columnLayout === "double"
                        }

                        onSelectedValueChanged: {
                            if (!readingSettingsPage.isSyncing && selectedValue && selectedValue !== bookManager.columnLayout) {
                                bookManager.setColumnLayout(selectedValue);
                            }
                        }
                    }
                }

                // Section 1B: Vùng chạm màn hình đọc (Kobo-style Tap Zones)
                SectionHeader {
                    title: qsTr("VÙNG CHẠM MÀN HÌNH ĐỌC") + Retranslate.onLanguageChanged
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(8)
                    bottomPadding: bookManager.dp(12)
                    leftPadding: bookManager.dp(16)
                    rightPadding: bookManager.dp(16)
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    Label {
                        horizontalAlignment: HorizontalAlignment.Fill
                        bottomMargin: bookManager.dp(10)
                        multiline: true
                        text: qsTr("Chạm vùng màn hình để lật trang & mở menu") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: Color.create(bookManager.uiMuted)
                    }

                    Container {
                        id: tapZoneGrid
                        property int tileW: Math.floor((bookManager.screenWidth - bookManager.dp(32) - bookManager.dp(24)) / 4)
                        property int tileH: bookManager.isSquareScreen ? tileW : Math.round(tileW * 16 / 9)
                        property int selPad: bookManager.dp(2)
                        property int normPad: Math.max(1, bookManager.dp(1))
                        horizontalAlignment: HorizontalAlignment.Fill
                        layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                        // Preset 1: Left | Menu | Right (sides)
                        Container {
                            preferredWidth: tapZoneGrid.tileW
                            minWidth: tapZoneGrid.tileW
                            maxWidth: tapZoneGrid.tileW
                            preferredHeight: tapZoneGrid.tileH
                            minHeight: tapZoneGrid.tileH
                            maxHeight: tapZoneGrid.tileH
                            rightMargin: bookManager.dp(8)
                            leftPadding: bookManager.tapZoneMode === "sides" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            rightPadding: bookManager.tapZoneMode === "sides" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            topPadding: bookManager.tapZoneMode === "sides" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            bottomPadding: bookManager.tapZoneMode === "sides" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            background: Color.create(bookManager.tapZoneMode === "sides" ? "#F59E0B" : "#B86B22")
                            gestureHandlers: [
                                TapHandler { onTapped: { bookManager.setTapZoneMode("sides"); } }
                            ]
                            Container {
                                id: tileSidesInner
                                property int inW: tapZoneGrid.tileW - 2 * (bookManager.tapZoneMode === "sides" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                property int inH: tapZoneGrid.tileH - 2 * (bookManager.tapZoneMode === "sides" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                horizontalAlignment: HorizontalAlignment.Fill
                                verticalAlignment: VerticalAlignment.Fill
                                background: bookManager.tapZoneMode === "sides" ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }
                                Container {
                                    preferredWidth: Math.round(tileSidesInner.inW * 0.30)
                                    preferredHeight: tileSidesInner.inH
                                    layout: DockLayout {}
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: "<"
                                        textStyle.base: SystemDefaults.TextStyles.BodyText
                                        textStyle.color: Color.create(bookManager.uiInk)
                                    }
                                }
                                Container { preferredWidth: 1; preferredHeight: tileSidesInner.inH; background: Color.create("#66F59E0B") }
                                Container {
                                    preferredWidth: Math.round(tileSidesInner.inW * 0.40) - 2
                                    preferredHeight: tileSidesInner.inH
                                    layout: DockLayout {}
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: "≡"
                                        textStyle.base: SystemDefaults.TextStyles.BodyText
                                        textStyle.fontWeight: FontWeight.Bold
                                        textStyle.color: Color.create("#F59E0B")
                                    }
                                }
                                Container { preferredWidth: 1; preferredHeight: tileSidesInner.inH; background: Color.create("#66F59E0B") }
                                Container {
                                    preferredWidth: tileSidesInner.inW - Math.round(tileSidesInner.inW * 0.30) - Math.round(tileSidesInner.inW * 0.40)
                                    preferredHeight: tileSidesInner.inH
                                    layout: DockLayout {}
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: ">"
                                        textStyle.base: SystemDefaults.TextStyles.BodyText
                                        textStyle.color: Color.create(bookManager.uiInk)
                                    }
                                }
                            }
                        }

                        // Preset 2: Left Back | Wide Right Next + Bottom-Center Menu (l_bottom)
                        Container {
                            preferredWidth: tapZoneGrid.tileW
                            minWidth: tapZoneGrid.tileW
                            maxWidth: tapZoneGrid.tileW
                            preferredHeight: tapZoneGrid.tileH
                            minHeight: tapZoneGrid.tileH
                            maxHeight: tapZoneGrid.tileH
                            rightMargin: bookManager.dp(8)
                            leftPadding: bookManager.tapZoneMode === "l_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            rightPadding: bookManager.tapZoneMode === "l_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            topPadding: bookManager.tapZoneMode === "l_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            bottomPadding: bookManager.tapZoneMode === "l_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            background: Color.create(bookManager.tapZoneMode === "l_bottom" ? "#F59E0B" : "#B86B22")
                            gestureHandlers: [
                                TapHandler { onTapped: { bookManager.setTapZoneMode("l_bottom"); } }
                            ]
                            Container {
                                id: tileLBottomInner
                                property int inW: tapZoneGrid.tileW - 2 * (bookManager.tapZoneMode === "l_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                property int inH: tapZoneGrid.tileH - 2 * (bookManager.tapZoneMode === "l_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                horizontalAlignment: HorizontalAlignment.Fill
                                verticalAlignment: VerticalAlignment.Fill
                                background: bookManager.tapZoneMode === "l_bottom" ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                                layout: DockLayout {}
                                Container {
                                    preferredWidth: tileLBottomInner.inW
                                    preferredHeight: tileLBottomInner.inH
                                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }
                                    Container {
                                        preferredWidth: Math.round(tileLBottomInner.inW * 0.33)
                                        preferredHeight: tileLBottomInner.inH
                                        layout: DockLayout {}
                                        Label {
                                            horizontalAlignment: HorizontalAlignment.Center
                                            verticalAlignment: VerticalAlignment.Center
                                            text: "<"
                                            textStyle.base: SystemDefaults.TextStyles.BodyText
                                            textStyle.color: Color.create(bookManager.uiInk)
                                        }
                                    }
                                    Container { preferredWidth: 1; preferredHeight: tileLBottomInner.inH; background: Color.create("#66F59E0B") }
                                    Container {
                                        preferredWidth: tileLBottomInner.inW - Math.round(tileLBottomInner.inW * 0.33) - 1
                                        preferredHeight: tileLBottomInner.inH
                                        layout: DockLayout {}
                                        Label {
                                            horizontalAlignment: HorizontalAlignment.Center
                                            verticalAlignment: VerticalAlignment.Center
                                            text: ">"
                                            textStyle.base: SystemDefaults.TextStyles.BodyText
                                            textStyle.color: Color.create(bookManager.uiInk)
                                        }
                                    }
                                }
                                Container {
                                    horizontalAlignment: HorizontalAlignment.Center
                                    verticalAlignment: VerticalAlignment.Bottom
                                    preferredWidth: Math.round(tileLBottomInner.inW * 0.36)
                                    preferredHeight: Math.round(tileLBottomInner.inH * 0.25)
                                    layout: DockLayout {}
                                    Container { horizontalAlignment: HorizontalAlignment.Fill; verticalAlignment: VerticalAlignment.Top; preferredHeight: 1; background: Color.create("#66F59E0B") }
                                    Container { horizontalAlignment: HorizontalAlignment.Left; verticalAlignment: VerticalAlignment.Fill; preferredWidth: 1; background: Color.create("#66F59E0B") }
                                    Container { horizontalAlignment: HorizontalAlignment.Right; verticalAlignment: VerticalAlignment.Fill; preferredWidth: 1; background: Color.create("#66F59E0B") }
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: "≡"
                                        textStyle.base: SystemDefaults.TextStyles.SmallText
                                        textStyle.fontWeight: FontWeight.Bold
                                        textStyle.color: Color.create("#F59E0B")
                                    }
                                }
                            }
                        }

                        // Preset 3: Wide Left Next | Right Back + Bottom-Center Menu (r_bottom)
                        Container {
                            preferredWidth: tapZoneGrid.tileW
                            minWidth: tapZoneGrid.tileW
                            maxWidth: tapZoneGrid.tileW
                            preferredHeight: tapZoneGrid.tileH
                            minHeight: tapZoneGrid.tileH
                            maxHeight: tapZoneGrid.tileH
                            rightMargin: bookManager.dp(8)
                            leftPadding: bookManager.tapZoneMode === "r_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            rightPadding: bookManager.tapZoneMode === "r_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            topPadding: bookManager.tapZoneMode === "r_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            bottomPadding: bookManager.tapZoneMode === "r_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            background: Color.create(bookManager.tapZoneMode === "r_bottom" ? "#F59E0B" : "#B86B22")
                            gestureHandlers: [
                                TapHandler { onTapped: { bookManager.setTapZoneMode("r_bottom"); } }
                            ]
                            Container {
                                id: tileRBottomInner
                                property int inW: tapZoneGrid.tileW - 2 * (bookManager.tapZoneMode === "r_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                property int inH: tapZoneGrid.tileH - 2 * (bookManager.tapZoneMode === "r_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                horizontalAlignment: HorizontalAlignment.Fill
                                verticalAlignment: VerticalAlignment.Fill
                                background: bookManager.tapZoneMode === "r_bottom" ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                                layout: DockLayout {}
                                Container {
                                    preferredWidth: tileRBottomInner.inW
                                    preferredHeight: tileRBottomInner.inH
                                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }
                                    Container {
                                        preferredWidth: Math.round(tileRBottomInner.inW * 0.67)
                                        preferredHeight: tileRBottomInner.inH
                                        layout: DockLayout {}
                                        Label {
                                            horizontalAlignment: HorizontalAlignment.Center
                                            verticalAlignment: VerticalAlignment.Center
                                            text: ">"
                                            textStyle.base: SystemDefaults.TextStyles.BodyText
                                            textStyle.color: Color.create(bookManager.uiInk)
                                        }
                                    }
                                    Container { preferredWidth: 1; preferredHeight: tileRBottomInner.inH; background: Color.create("#66F59E0B") }
                                    Container {
                                        preferredWidth: tileRBottomInner.inW - Math.round(tileRBottomInner.inW * 0.67) - 1
                                        preferredHeight: tileRBottomInner.inH
                                        layout: DockLayout {}
                                        Label {
                                            horizontalAlignment: HorizontalAlignment.Center
                                            verticalAlignment: VerticalAlignment.Center
                                            text: "<"
                                            textStyle.base: SystemDefaults.TextStyles.BodyText
                                            textStyle.color: Color.create(bookManager.uiInk)
                                        }
                                    }
                                }
                                Container {
                                    horizontalAlignment: HorizontalAlignment.Center
                                    verticalAlignment: VerticalAlignment.Bottom
                                    preferredWidth: Math.round(tileRBottomInner.inW * 0.36)
                                    preferredHeight: Math.round(tileRBottomInner.inH * 0.25)
                                    layout: DockLayout {}
                                    Container { horizontalAlignment: HorizontalAlignment.Fill; verticalAlignment: VerticalAlignment.Top; preferredHeight: 1; background: Color.create("#66F59E0B") }
                                    Container { horizontalAlignment: HorizontalAlignment.Left; verticalAlignment: VerticalAlignment.Fill; preferredWidth: 1; background: Color.create("#66F59E0B") }
                                    Container { horizontalAlignment: HorizontalAlignment.Right; verticalAlignment: VerticalAlignment.Fill; preferredWidth: 1; background: Color.create("#66F59E0B") }
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: "≡"
                                        textStyle.base: SystemDefaults.TextStyles.SmallText
                                        textStyle.fontWeight: FontWeight.Bold
                                        textStyle.color: Color.create("#F59E0B")
                                    }
                                }
                            }
                        }

                        // Preset 4: Top Back / Middle Menu / Bottom Next (top_bottom)
                        Container {
                            preferredWidth: tapZoneGrid.tileW
                            minWidth: tapZoneGrid.tileW
                            maxWidth: tapZoneGrid.tileW
                            preferredHeight: tapZoneGrid.tileH
                            minHeight: tapZoneGrid.tileH
                            maxHeight: tapZoneGrid.tileH
                            leftPadding: bookManager.tapZoneMode === "top_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            rightPadding: bookManager.tapZoneMode === "top_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            topPadding: bookManager.tapZoneMode === "top_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            bottomPadding: bookManager.tapZoneMode === "top_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad
                            background: Color.create(bookManager.tapZoneMode === "top_bottom" ? "#F59E0B" : "#B86B22")
                            gestureHandlers: [
                                TapHandler { onTapped: { bookManager.setTapZoneMode("top_bottom"); } }
                            ]
                            Container {
                                id: tileTopBottomInner
                                property int inW: tapZoneGrid.tileW - 2 * (bookManager.tapZoneMode === "top_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                property int inH: tapZoneGrid.tileH - 2 * (bookManager.tapZoneMode === "top_bottom" ? tapZoneGrid.selPad : tapZoneGrid.normPad)
                                horizontalAlignment: HorizontalAlignment.Fill
                                verticalAlignment: VerticalAlignment.Fill
                                background: bookManager.tapZoneMode === "top_bottom" ? Color.create(bookManager.uiActive) : (bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF"))
                                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                                Container {
                                    preferredWidth: tileTopBottomInner.inW
                                    preferredHeight: Math.floor((tileTopBottomInner.inH - 2) / 3)
                                    layout: DockLayout {}
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: "<"
                                        textStyle.base: SystemDefaults.TextStyles.BodyText
                                        textStyle.color: Color.create(bookManager.uiInk)
                                    }
                                }
                                Container { preferredHeight: 1; preferredWidth: tileTopBottomInner.inW; background: Color.create("#66F59E0B") }
                                Container {
                                    preferredWidth: tileTopBottomInner.inW
                                    preferredHeight: Math.floor((tileTopBottomInner.inH - 2) / 3)
                                    layout: DockLayout {}
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: "≡"
                                        textStyle.base: SystemDefaults.TextStyles.BodyText
                                        textStyle.fontWeight: FontWeight.Bold
                                        textStyle.color: Color.create("#F59E0B")
                                    }
                                }
                                Container { preferredHeight: 1; preferredWidth: tileTopBottomInner.inW; background: Color.create("#66F59E0B") }
                                Container {
                                    preferredWidth: tileTopBottomInner.inW
                                    preferredHeight: tileTopBottomInner.inH - 2 - (2 * Math.floor((tileTopBottomInner.inH - 2) / 3))
                                    layout: DockLayout {}
                                    Label {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        verticalAlignment: VerticalAlignment.Center
                                        text: ">"
                                        textStyle.base: SystemDefaults.TextStyles.BodyText
                                        textStyle.color: Color.create(bookManager.uiInk)
                                    }
                                }
                            }
                        }
                    }
                }

                ToggleableListItem {
                    title: qsTr("Chạm để lật trang") + Retranslate.onLanguageChanged
                    subtitle: qsTr("Tắt để chỉ vuốt chuyển trang") + Retranslate.onLanguageChanged
                    checked: bookManager.tapToTurnEnabled
                    showDivider: false
                    onToggled: {
                        if (checked !== bookManager.tapToTurnEnabled) {
                            bookManager.setTapToTurnEnabled(checked);
                        }
                    }
                }

                // Section 2: Truyện tranh & Manga
                SectionHeader {
                    title: qsTr("TRUYỆN TRANH & MANGA") + Retranslate.onLanguageChanged
                }

                ToggleableListItem {
                    title: qsTr("Chế độ Manga (Phải qua Trái)") + Retranslate.onLanguageChanged
                    subtitle: qsTr("Đọc từ phải sang trái") + Retranslate.onLanguageChanged
                    checked: bookManager.mangaRtlMode
                    showDivider: false
                    onToggled: {
                        if (checked !== bookManager.mangaRtlMode) {
                            bookManager.mangaRtlMode = checked;
                        }
                    }
                }

                // Section 3: Mục tiêu & Phím cứng
                SectionHeader {
                    topMargin: bookManager.dp(8)
                    title: qsTr("MỤC TIÊU & PHÍM CỨNG") + Retranslate.onLanguageChanged
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(10)
                    bottomPadding: bookManager.dp(8)
                    leftPadding: bookManager.dp(16)
                    rightPadding: bookManager.dp(16)

                    DropDown {
                        id: dailyGoalDropDown
                        title: qsTr("Mục tiêu đọc hằng ngày") + Retranslate.onLanguageChanged

                        Option {
                            text: "10 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 10
                            selected: bookManager.dailyGoalMinutes === 10
                        }
                        Option {
                            text: "15 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 15
                            selected: bookManager.dailyGoalMinutes === 15
                        }
                        Option {
                            text: "30 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 30
                            selected: bookManager.dailyGoalMinutes === 30
                        }
                        Option {
                            text: "45 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 45
                            selected: bookManager.dailyGoalMinutes === 45
                        }
                        Option {
                            text: "60 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 60
                            selected: bookManager.dailyGoalMinutes === 60
                        }
                        Option {
                            text: "90 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 90
                            selected: bookManager.dailyGoalMinutes === 90
                        }
                        Option {
                            text: "120 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 120
                            selected: bookManager.dailyGoalMinutes === 120
                        }

                        onSelectedValueChanged: {
                            if (selectedValue && selectedValue !== bookManager.dailyGoalMinutes) {
                                bookManager.setDailyGoalMinutes(selectedValue);
                            }
                        }
                    }
                }

                ToggleableListItem {
                    title: qsTr("Lật trang bằng phím âm lượng") + Retranslate.onLanguageChanged
                    subtitle: qsTr("Dùng nút Âm lượng để lật trang (tắt khi đọc TTS)") + Retranslate.onLanguageChanged
                    checked: bookManager.volumeKeyTurnEnabled
                    onToggled: {
                        if (checked !== bookManager.volumeKeyTurnEnabled) {
                            bookManager.setVolumeKeyTurnEnabled(checked);
                        }
                    }
                }

                ToggleableListItem {
                    title: qsTr("Đảo chiều phím âm lượng") + Retranslate.onLanguageChanged
                    subtitle: qsTr("Tăng = trang sau, Giảm = trang trước") + Retranslate.onLanguageChanged
                    checked: bookManager.invertVolumeKeys
                    showDivider: false
                    onToggled: {
                        if (checked !== bookManager.invertVolumeKeys) {
                            bookManager.setInvertVolumeKeys(checked);
                        }
                    }
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(10)
                    bottomPadding: bookManager.dp(16)
                    leftPadding: bookManager.dp(16)
                    rightPadding: bookManager.dp(16)

                    DropDown {
                        title: qsTr("Nhắc nghỉ mắt (Pomodoro)") + Retranslate.onLanguageChanged
                        Option {
                            text: qsTr("Tắt") + Retranslate.onLanguageChanged
                            value: 0
                            selected: bookManager.eyeRestMinutes === 0
                        }
                        Option {
                            text: "20 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 20
                            selected: bookManager.eyeRestMinutes === 20
                        }
                        Option {
                            text: "30 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 30
                            selected: bookManager.eyeRestMinutes === 30
                        }
                        Option {
                            text: "45 " + (bookManager.language === "en" ? "min" : "phút")
                            value: 45
                            selected: bookManager.eyeRestMinutes === 45
                        }
                        onSelectedValueChanged: {
                            if (selectedValue !== undefined && selectedValue !== bookManager.eyeRestMinutes) {
                                bookManager.setEyeRestMinutes(selectedValue);
                            }
                        }
                    }
                }
            }
        }
    }
}
