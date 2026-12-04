import bb.cascades 1.3
import bb.cascades.pickers 1.0
import bb.system 1.2

Container {
    id: displayContent

    horizontalAlignment: HorizontalAlignment.Fill
    background: Color.create(bookManager.uiBg)

    property variant dynamicFontOptions: []

    function formatHourText(h) {
        return (h < 10 ? "0" : "") + h + ":00";
    }

    function rebuildCustomFontOptions() {
        for (var i = 0; i < dynamicFontOptions.length; ++i) {
            var oldOpt = dynamicFontOptions[i];
            if (oldOpt) {
                fontFamilyDropDown.remove(oldOpt);
                oldOpt.destroy();
            }
        }
        dynamicFontOptions = [];
        var list = bookManager.customFonts;
        var created = [];
        for (var j = 0; j < list.length; ++j) {
            var item = list[j];
            if (!item || !item.value) continue;
            var opt = dynamicOptionDef.createObject(fontFamilyDropDown);
            if (opt) {
                opt.text = item.name;
                opt.value = item.value;
                opt.selected = (bookManager.fontFamily === item.value);
                fontFamilyDropDown.add(opt);
                created.push(opt);
            }
        }
        dynamicFontOptions = created;
    }

    onCreationCompleted: {
        rebuildCustomFontOptions();
        bookManager.customFontsChanged.connect(rebuildCustomFontOptions);
    }

    function cleanup() {
        try {
            if (typeof bookManager !== "undefined" && bookManager) {
                bookManager.customFontsChanged.disconnect(rebuildCustomFontOptions);
            }
        } catch (e) {}
    }

    attachedObjects: [
        ComponentDefinition {
            id: dynamicOptionDef
            Option {}
        },
        FilePicker {
            id: fontImportPicker
            type: FileType.Other
            title: qsTr("Nhập phông chữ") + Retranslate.onLanguageChanged
            filter: ["*.ttf", "*.otf"]
            directories: [
                "/accounts/1000/shared/downloads",
                "/accounts/1000/shared/documents",
                "/accounts/1000/shared/documents/fonts",
                "/accounts/1000/removable/sdcard/Download",
                "/accounts/1000/removable/sdcard2"
            ]
            onFileSelected: {
                if (selectedFiles.length > 0) {
                    if (bookManager.importCustomFont(selectedFiles[0])) {
                        fontToast.body = qsTr("Đã thêm và chọn phông chữ mới") + Retranslate.onLanguageChanged;
                    } else {
                        fontToast.body = qsTr("Không thể nhập tệp phông chữ này") + Retranslate.onLanguageChanged;
                    }
                    fontToast.show();
                }
            }
        },
        SystemToast {
            id: fontToast
            body: ""
        }
    ]

    // =========================================================
    // Section 1: GIAO DIỆN ỨNG DỤNG
    // =========================================================
    SectionHeader {
        topMargin: bookManager.dp(8)
        title: qsTr("GIAO DIỆN ỨNG DỤNG") + Retranslate.onLanguageChanged
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        leftPadding: bookManager.dp(16)
        rightPadding: bookManager.dp(16)
        topPadding: bookManager.dp(10)
        bottomPadding: bookManager.dp(14)

        DropDown {
            id: appThemeDropDown
            title: qsTr("Chủ đề") + Retranslate.onLanguageChanged

            Option {
                text: qsTr("Tối") + Retranslate.onLanguageChanged
                value: "dark"
                selected: bookManager.appTheme === "dark"
            }
            Option {
                text: qsTr("Sáng") + Retranslate.onLanguageChanged
                value: "light"
                selected: bookManager.appTheme === "light"
            }

            onSelectedValueChanged: {
                if (selectedValue && selectedValue !== bookManager.appTheme) {
                    bookManager.setAppTheme(selectedValue);
                }
            }
        }

        DropDown {
            id: appLanguageDropDown
            topMargin: bookManager.dp(10)
            title: qsTr("Ngôn ngữ") + Retranslate.onLanguageChanged

            Option {
                text: "Tiếng Việt"
                value: "vi"
                selected: bookManager.language === "vi"
            }
            Option {
                text: "English"
                value: "en"
                selected: bookManager.language === "en"
            }
            Option {
                text: "简体中文"
                value: "zh-CN"
                selected: bookManager.language === "zh-CN"
            }
            Option {
                text: "繁體中文"
                value: "zh-TW"
                selected: bookManager.language === "zh-TW"
            }
            Option {
                text: "Español"
                value: "es"
                selected: bookManager.language === "es"
            }
            Option {
                text: "Français"
                value: "fr"
                selected: bookManager.language === "fr"
            }
            Option {
                text: "Deutsch"
                value: "de"
                selected: bookManager.language === "de"
            }
            Option {
                text: "Русский"
                value: "ru"
                selected: bookManager.language === "ru"
            }
            Option {
                text: "日本語"
                value: "ja"
                selected: bookManager.language === "ja"
            }
            Option {
                text: "Português"
                value: "pt"
                selected: bookManager.language === "pt"
            }

            onSelectedValueChanged: {
                if (selectedValue && selectedValue !== bookManager.language) {
                    bookManager.setLanguage(selectedValue);
                }
            }
        }
    }

    // =========================================================
    // Section 2: TRONG SÁCH (IN BOOKS)
    // =========================================================
    SectionHeader {
        title: qsTr("TRONG SÁCH") + Retranslate.onLanguageChanged
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        leftPadding: bookManager.dp(16)
        rightPadding: bookManager.dp(16)
        topPadding: bookManager.dp(10)
        bottomPadding: bookManager.dp(14)

        DropDown {
            id: themeDropDown
            title: qsTr("Màu nền trang đọc") + Retranslate.onLanguageChanged

            Option {
                text: qsTr("Tối") + Retranslate.onLanguageChanged
                value: "dark"
                selected: bookManager.theme === "dark"
            }
            Option {
                text: qsTr("Vàng dịu") + Retranslate.onLanguageChanged
                value: "sepia"
                selected: bookManager.theme === "sepia"
            }
            Option {
                text: qsTr("Sáng") + Retranslate.onLanguageChanged
                value: "light"
                selected: bookManager.theme === "light"
            }

            onSelectedValueChanged: {
                if (selectedValue && selectedValue !== bookManager.theme) {
                    bookManager.setTheme(selectedValue);
                }
            }
        }
    }

    // =========================================================
    // Section 3: CỠ CHỮ & GIÃN DÒNG (hidden on fixed-layout PDF)
    // =========================================================
    Container {
        visible: !bookManager.isPdf || bookManager.isPdfReflow
        horizontalAlignment: HorizontalAlignment.Fill

        SectionHeader {
            title: qsTr("CỠ CHỮ & GIÃN DÒNG") + Retranslate.onLanguageChanged
        }

        SliderStepperRow {
            labelText: qsTr("Cỡ chữ:") + Retranslate.onLanguageChanged
            unit: " px"
            currentValue: bookManager.fontSize
            minValue: 10
            maxValue: 36
            step: 1
            onValueSelected: {
                bookManager.setFontSize(newValue);
            }
        }

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            leftPadding: bookManager.dp(16)
            rightPadding: bookManager.dp(16)
            bottomPadding: bookManager.dp(14)

            DropDown {
                id: fontFamilyDropDown
                topMargin: bookManager.dp(4)
                title: qsTr("Phông chữ") + Retranslate.onLanguageChanged

                Option {
                    text: qsTr("Mặc định (Slate Pro)") + Retranslate.onLanguageChanged
                    value: "sans"
                    selected: bookManager.fontFamily === "sans" || bookManager.fontFamily === ""
                }
                Option {
                    text: "Georgia"
                    value: "serif"
                    selected: bookManager.fontFamily === "serif"
                }
                Option {
                    text: "Times New Roman"
                    value: "times"
                    selected: bookManager.fontFamily === "times"
                }
                Option {
                    text: "Garamond"
                    value: "garamond"
                    selected: bookManager.fontFamily === "garamond"
                }
                Option {
                    text: "Courier New"
                    value: "monospace"
                    selected: bookManager.fontFamily === "monospace"
                }
                Option {
                    text: qsTr("Nguyên bản sách") + Retranslate.onLanguageChanged
                    value: "original"
                    selected: bookManager.fontFamily === "original"
                }

                onSelectedValueChanged: {
                    if (selectedValue && selectedValue !== bookManager.fontFamily) {
                        bookManager.setFontFamily(selectedValue);
                    }
                }
            }

            // Import Font button right below Font Family selector
            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                topMargin: bookManager.dp(8)
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                Button {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    text: qsTr("Nhập phông (.ttf / .otf)") + Retranslate.onLanguageChanged
                    onClicked: {
                        fontImportPicker.open();
                    }
                }

                Button {
                    leftMargin: bookManager.dp(8)
                    text: qsTr("Quét lại") + Retranslate.onLanguageChanged
                    onClicked: {
                        bookManager.refreshCustomFonts();
                        fontToast.body = qsTr("Đã tìm thấy %1 phông chữ tùy chỉnh").arg(bookManager.customFonts.length) + Retranslate.onLanguageChanged;
                        fontToast.show();
                    }
                }
            }

            DropDown {
                id: lineSpacingDropDown
                topMargin: bookManager.dp(12)
                title: qsTr("Cách dòng") + Retranslate.onLanguageChanged

                Option {
                    text: qsTr("Hẹp") + Retranslate.onLanguageChanged
                    description: "1.2x"
                    value: "tight"
                    selected: bookManager.lineSpacing === "tight"
                }
                Option {
                    text: qsTr("Chuẩn") + Retranslate.onLanguageChanged
                    description: "1.5x"
                    value: "normal"
                    selected: bookManager.lineSpacing === "normal" || bookManager.lineSpacing === ""
                }
                Option {
                    text: qsTr("Thoáng") + Retranslate.onLanguageChanged
                    description: "1.8x"
                    value: "loose"
                    selected: bookManager.lineSpacing === "loose"
                }

                onSelectedValueChanged: {
                    if (selectedValue && selectedValue !== bookManager.lineSpacing) {
                        bookManager.setLineSpacing(selectedValue);
                    }
                }
            }

            // Text Alignment: 4 equal-width icon tiles across the row
            Label {
                topMargin: bookManager.dp(14)
                bottomMargin: bookManager.dp(8)
                text: qsTr("Căn lề văn bản") + Retranslate.onLanguageChanged
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.fontWeight: FontWeight.W500
                textStyle.color: Color.create(bookManager.uiMuted)
            }

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                // Align Left
                Container {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    preferredWidth: 0
                    preferredHeight: bookManager.dp(66)
                    minHeight: bookManager.dp(66)
                    maxHeight: bookManager.dp(66)
                    rightMargin: bookManager.dp(10)
                    layout: DockLayout {}
                    leftPadding: bookManager.textAlign === "left" ? bookManager.dp(2) : bookManager.dp(1)
                    rightPadding: bookManager.textAlign === "left" ? bookManager.dp(2) : bookManager.dp(1)
                    topPadding: bookManager.textAlign === "left" ? bookManager.dp(2) : bookManager.dp(1)
                    bottomPadding: bookManager.textAlign === "left" ? bookManager.dp(2) : bookManager.dp(1)
                    background: Color.create(bookManager.textAlign === "left" ? bookManager.uiAccent : (bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0"))
                    gestureHandlers: [ TapHandler { onTapped: { bookManager.setTextAlign("left"); } } ]
                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        verticalAlignment: VerticalAlignment.Fill
                        background: Color.create(bookManager.textAlign === "left" ? bookManager.uiActive : (bookManager.appTheme === "dark" ? "#000000" : "#FFFFFF"))
                        layout: DockLayout {}
                        Container {
                            preferredWidth: bookManager.dp(34)
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                            Container { horizontalAlignment: HorizontalAlignment.Left; preferredWidth: bookManager.dp(34); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "left" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Left; preferredWidth: bookManager.dp(22); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "left" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Left; preferredWidth: bookManager.dp(29); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "left" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Left; preferredWidth: bookManager.dp(18); preferredHeight: bookManager.dp(3); background: Color.create(bookManager.textAlign === "left" ? bookManager.uiAccent : bookManager.uiInk) }
                        }
                    }
                }

                // Align Center
                Container {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    preferredWidth: 0
                    preferredHeight: bookManager.dp(66)
                    minHeight: bookManager.dp(66)
                    maxHeight: bookManager.dp(66)
                    rightMargin: bookManager.dp(10)
                    layout: DockLayout {}
                    leftPadding: bookManager.textAlign === "center" ? bookManager.dp(2) : bookManager.dp(1)
                    rightPadding: bookManager.textAlign === "center" ? bookManager.dp(2) : bookManager.dp(1)
                    topPadding: bookManager.textAlign === "center" ? bookManager.dp(2) : bookManager.dp(1)
                    bottomPadding: bookManager.textAlign === "center" ? bookManager.dp(2) : bookManager.dp(1)
                    background: Color.create(bookManager.textAlign === "center" ? bookManager.uiAccent : (bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0"))
                    gestureHandlers: [ TapHandler { onTapped: { bookManager.setTextAlign("center"); } } ]
                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        verticalAlignment: VerticalAlignment.Fill
                        background: Color.create(bookManager.textAlign === "center" ? bookManager.uiActive : (bookManager.appTheme === "dark" ? "#000000" : "#FFFFFF"))
                        layout: DockLayout {}
                        Container {
                            preferredWidth: bookManager.dp(34)
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                            Container { horizontalAlignment: HorizontalAlignment.Center; preferredWidth: bookManager.dp(34); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "center" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Center; preferredWidth: bookManager.dp(22); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "center" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Center; preferredWidth: bookManager.dp(29); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "center" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Center; preferredWidth: bookManager.dp(18); preferredHeight: bookManager.dp(3); background: Color.create(bookManager.textAlign === "center" ? bookManager.uiAccent : bookManager.uiInk) }
                        }
                    }
                }

                // Align Right
                Container {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    preferredWidth: 0
                    preferredHeight: bookManager.dp(66)
                    minHeight: bookManager.dp(66)
                    maxHeight: bookManager.dp(66)
                    rightMargin: bookManager.dp(10)
                    layout: DockLayout {}
                    leftPadding: bookManager.textAlign === "right" ? bookManager.dp(2) : bookManager.dp(1)
                    rightPadding: bookManager.textAlign === "right" ? bookManager.dp(2) : bookManager.dp(1)
                    topPadding: bookManager.textAlign === "right" ? bookManager.dp(2) : bookManager.dp(1)
                    bottomPadding: bookManager.textAlign === "right" ? bookManager.dp(2) : bookManager.dp(1)
                    background: Color.create(bookManager.textAlign === "right" ? bookManager.uiAccent : (bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0"))
                    gestureHandlers: [ TapHandler { onTapped: { bookManager.setTextAlign("right"); } } ]
                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        verticalAlignment: VerticalAlignment.Fill
                        background: Color.create(bookManager.textAlign === "right" ? bookManager.uiActive : (bookManager.appTheme === "dark" ? "#000000" : "#FFFFFF"))
                        layout: DockLayout {}
                        Container {
                            preferredWidth: bookManager.dp(34)
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                            Container { horizontalAlignment: HorizontalAlignment.Right; preferredWidth: bookManager.dp(34); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "right" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Right; preferredWidth: bookManager.dp(22); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "right" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Right; preferredWidth: bookManager.dp(29); preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "right" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Right; preferredWidth: bookManager.dp(18); preferredHeight: bookManager.dp(3); background: Color.create(bookManager.textAlign === "right" ? bookManager.uiAccent : bookManager.uiInk) }
                        }
                    }
                }

                // Justify
                Container {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    preferredWidth: 0
                    preferredHeight: bookManager.dp(66)
                    minHeight: bookManager.dp(66)
                    maxHeight: bookManager.dp(66)
                    layout: DockLayout {}
                    leftPadding: bookManager.textAlign === "justify" ? bookManager.dp(2) : bookManager.dp(1)
                    rightPadding: bookManager.textAlign === "justify" ? bookManager.dp(2) : bookManager.dp(1)
                    topPadding: bookManager.textAlign === "justify" ? bookManager.dp(2) : bookManager.dp(1)
                    bottomPadding: bookManager.textAlign === "justify" ? bookManager.dp(2) : bookManager.dp(1)
                    background: Color.create(bookManager.textAlign === "justify" ? bookManager.uiAccent : (bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0"))
                    gestureHandlers: [ TapHandler { onTapped: { bookManager.setTextAlign("justify"); } } ]
                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        verticalAlignment: VerticalAlignment.Fill
                        background: Color.create(bookManager.textAlign === "justify" ? bookManager.uiActive : (bookManager.appTheme === "dark" ? "#000000" : "#FFFFFF"))
                        layout: DockLayout {}
                        Container {
                            preferredWidth: bookManager.dp(34)
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                            Container { horizontalAlignment: HorizontalAlignment.Fill; preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "justify" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Fill; preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "justify" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Fill; preferredHeight: bookManager.dp(3); bottomMargin: bookManager.dp(5); background: Color.create(bookManager.textAlign === "justify" ? bookManager.uiAccent : bookManager.uiInk) }
                            Container { horizontalAlignment: HorizontalAlignment.Fill; preferredHeight: bookManager.dp(3); background: Color.create(bookManager.textAlign === "justify" ? bookManager.uiAccent : bookManager.uiInk) }
                        }
                    }
                }
            }

            ToggleableListItem {
                topMargin: bookManager.dp(12)
                title: qsTr("Bỏ CSS gốc của sách") + Retranslate.onLanguageChanged
                subtitle: qsTr("Ưu tiên định dạng chuẩn của Libris") + Retranslate.onLanguageChanged
                checked: bookManager.overridePublisherCss
                onToggled: {
                    bookManager.setOverridePublisherCss(checked);
                }
            }

            // Paragraph Indent: Native DropDown selector
            DropDown {
                id: indentDropDown
                topMargin: bookManager.dp(12)
                title: qsTr("Thụt đầu dòng") + Retranslate.onLanguageChanged

                Option {
                    text: qsTr("Không") + Retranslate.onLanguageChanged
                    description: "0"
                    value: "none"
                    selected: bookManager.paragraphIndent === "none"
                }
                Option {
                    text: qsTr("Chuẩn (1.5em)") + Retranslate.onLanguageChanged
                    value: "normal"
                    selected: bookManager.paragraphIndent !== "none" && bookManager.paragraphIndent !== "deep"
                }
                Option {
                    text: qsTr("Sâu (2.2em)") + Retranslate.onLanguageChanged
                    value: "deep"
                    selected: bookManager.paragraphIndent === "deep"
                }

                onSelectedValueChanged: {
                    if (selectedValue && selectedValue !== bookManager.paragraphIndent) {
                        bookManager.setParagraphIndent(selectedValue);
                    }
                }
            }

            // Paragraph Spacing: Native DropDown selector
            DropDown {
                id: spacingDropDown
                topMargin: bookManager.dp(12)
                title: qsTr("Khoảng cách đoạn") + Retranslate.onLanguageChanged

                Option {
                    text: qsTr("Gọn") + Retranslate.onLanguageChanged
                    value: "compact"
                    selected: bookManager.paragraphSpacing === "compact"
                }
                Option {
                    text: qsTr("Chuẩn") + Retranslate.onLanguageChanged
                    value: "normal"
                    selected: bookManager.paragraphSpacing !== "compact" && bookManager.paragraphSpacing !== "wide"
                }
                Option {
                    text: qsTr("Thoáng") + Retranslate.onLanguageChanged
                    value: "wide"
                    selected: bookManager.paragraphSpacing === "wide"
                }

                onSelectedValueChanged: {
                    if (selectedValue && selectedValue !== bookManager.paragraphSpacing) {
                        bookManager.setParagraphSpacing(selectedValue);
                    }
                }
            }

            // Font Weight: Stepper on the left + Live weight demo box on the right
            Container {
                topMargin: bookManager.dp(14)
                bottomMargin: bookManager.dp(10)
                horizontalAlignment: HorizontalAlignment.Fill
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                Container {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    verticalAlignment: VerticalAlignment.Center
                    rightMargin: bookManager.dp(14)
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    Label {
                        bottomMargin: bookManager.dp(6)
                        text: qsTr("Độ đậm chữ") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.fontWeight: FontWeight.W500
                        textStyle.color: Color.create(bookManager.uiMuted)
                    }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                        Button {
                            text: "−"
                            preferredWidth: bookManager.dp(48)
                            preferredHeight: bookManager.dp(42)
                            minHeight: bookManager.dp(42)
                            enabled: bookManager.readerFontWeight > 300
                            onClicked: {
                                var weights = [300, 400, 500, 600, 700];
                                var idx = weights.indexOf(bookManager.readerFontWeight);
                                if (idx === -1) idx = 1;
                                if (idx > 0) bookManager.setReaderFontWeight(weights[idx - 1]);
                            }
                        }

                        Label {
                            layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                            verticalAlignment: VerticalAlignment.Center
                            text: bookManager.readerFontWeight
                            textStyle.base: SystemDefaults.TextStyles.BodyText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.textAlign: TextAlign.Center
                            textStyle.color: Color.create(bookManager.uiAccent)
                        }

                        Button {
                            text: "+"
                            preferredWidth: bookManager.dp(48)
                            preferredHeight: bookManager.dp(42)
                            minHeight: bookManager.dp(42)
                            enabled: bookManager.readerFontWeight < 700
                            onClicked: {
                                var weights = [300, 400, 500, 600, 700];
                                var idx = weights.indexOf(bookManager.readerFontWeight);
                                if (idx === -1) idx = 1;
                                if (idx < weights.length - 1) bookManager.setReaderFontWeight(weights[idx + 1]);
                            }
                        }
                    }
                }

                Container {
                    preferredWidth: bookManager.dp(88)
                    minWidth: bookManager.dp(88)
                    preferredHeight: bookManager.dp(74)
                    minHeight: bookManager.dp(74)
                    verticalAlignment: VerticalAlignment.Center
                    leftPadding: bookManager.dp(1)
                    rightPadding: bookManager.dp(1)
                    topPadding: bookManager.dp(1)
                    bottomPadding: bookManager.dp(1)
                    background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                    layout: DockLayout {}

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        verticalAlignment: VerticalAlignment.Fill
                        background: Color.create(bookManager.theme === "dark" ? "#000000" :
                                    (bookManager.theme === "sepia" ? "#F4ECD8" : "#FFFFFF"))
                        layout: DockLayout {}

                        Label {
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            text: "Aa"
                            textStyle.base: SystemDefaults.TextStyles.TitleText
                            textStyle.fontWeight: bookManager.readerFontWeight >= 700 ? FontWeight.Bold :
                                                  (bookManager.readerFontWeight >= 600 ? FontWeight.W500 :
                                                  (bookManager.readerFontWeight >= 500 ? FontWeight.Normal : FontWeight.W300))
                            textStyle.color: Color.create(bookManager.theme === "dark" ? "#F5EFE6" :
                                             (bookManager.theme === "sepia" ? "#3E2D1D" : "#111111"))
                        }
                    }
                }
            }

            DropDown {
                topMargin: bookManager.dp(8)
                title: qsTr("Độ sáng chữ nền Tối") + Retranslate.onLanguageChanged
                Option {
                    text: qsTr("Sáng rõ") + Retranslate.onLanguageChanged
                    value: "bright"
                    selected: bookManager.darkTextTone === "bright"
                }
                Option {
                    text: qsTr("Dịu mắt") + Retranslate.onLanguageChanged
                    value: "soft"
                    selected: bookManager.darkTextTone === "soft"
                }
                Option {
                    text: qsTr("Rất dịu (đọc đêm)") + Retranslate.onLanguageChanged
                    value: "dim"
                    selected: bookManager.darkTextTone === "dim"
                }
                onSelectedValueChanged: {
                    if (selectedValue && selectedValue !== bookManager.darkTextTone) {
                        bookManager.setDarkTextTone(selectedValue);
                    }
                }
            }

            // Live reader canvas preview card
            Container {
                topMargin: bookManager.dp(12)
                horizontalAlignment: HorizontalAlignment.Fill
                topPadding: 1
                bottomPadding: 1
                leftPadding: 1
                rightPadding: 1
                background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    background: bookManager.theme === "dark" ? Color.create("#000000") :
                                (bookManager.theme === "sepia" ? Color.create("#F4ECD8") : Color.create("#FFFFFF"))
                    leftPadding: Math.min(bookManager.dp(32), Math.max(bookManager.dp(10), bookManager.marginLeft))
                    rightPadding: Math.min(bookManager.dp(32), Math.max(bookManager.dp(10), bookManager.marginRight))
                    topPadding: Math.min(bookManager.dp(24), Math.max(bookManager.dp(10), bookManager.marginTop))
                    bottomPadding: Math.min(bookManager.dp(24), Math.max(bookManager.dp(10), bookManager.marginBottom))

                    Label {
                        text: qsTr("Văn bản mẫu xem trước hiển thị.") + Retranslate.onLanguageChanged
                        textStyle.fontSize: FontSize.PointValue
                        textStyle.fontSizeValue: Math.max(5.5, Math.min(16.0, bookManager.fontSize * 0.45))
                        textStyle.color: bookManager.theme === "dark" ? Color.create("#E0E0E0") :
                                         (bookManager.theme === "sepia" ? Color.create("#382818") : Color.create("#111111"))
                        multiline: true
                    }
                }
            }
        }
    }

    // =========================================================
    // Section 4: BẢO VỆ MẮT & TỰ ĐỘNG
    // =========================================================
    SectionHeader {
        title: qsTr("BẢO VỆ MẮT & TỰ ĐỘNG") + Retranslate.onLanguageChanged
    }

    ToggleableListItem {
        title: qsTr("Bionic Reading") + Retranslate.onLanguageChanged
        subtitle: qsTr("In đậm đầu từ giúp đọc nhanh") + Retranslate.onLanguageChanged
        checked: bookManager.bionicReading
        onToggled: {
            bookManager.setBionicReading(checked);
        }
    }

    ToggleableListItem {
        title: qsTr("Lọc ánh sáng ấm") + Retranslate.onLanguageChanged
        subtitle: qsTr("Giảm ánh sáng xanh ban đêm") + Retranslate.onLanguageChanged
        checked: bookManager.warmFilterEnabled
        showDivider: !bookManager.warmFilterEnabled
        onToggled: {
            bookManager.setWarmFilterEnabled(checked);
        }
    }

    Container {
        visible: bookManager.warmFilterEnabled
        horizontalAlignment: HorizontalAlignment.Fill
        background: bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF")

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            leftPadding: bookManager.dp(16)
            rightPadding: bookManager.dp(16)
            topPadding: bookManager.dp(4)
            bottomPadding: bookManager.dp(10)
            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }
                Label {
                    text: qsTr("Cường độ lọc ấm") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.SmallText
                    textStyle.color: Color.create(bookManager.uiMuted)
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                }
                Label {
                    text: bookManager.warmFilterIntensity + "%"
                    textStyle.base: SystemDefaults.TextStyles.SmallText
                    textStyle.fontWeight: FontWeight.W500
                    textStyle.color: Color.create(bookManager.uiAccent)
                }
            }

            Slider {
                id: warmIntensitySlider
                horizontalAlignment: HorizontalAlignment.Fill
                fromValue: 10
                toValue: 60
                value: bookManager.warmFilterIntensity
                onImmediateValueChanged: {
                    bookManager.setWarmFilterIntensity(Math.round(immediateValue));
                }
            }
        }

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            preferredHeight: 1
            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
        }
    }

    ToggleableListItem {
        title: qsTr("Thước đọc tập trung") + Retranslate.onLanguageChanged
        subtitle: qsTr("Làm mờ dòng xung quanh") + Retranslate.onLanguageChanged
        checked: bookManager.focusModeEnabled
        onToggled: {
            bookManager.setFocusModeEnabled(checked);
        }
    }

    ToggleableListItem {
        title: qsTr("Tự động chế độ Đêm") + Retranslate.onLanguageChanged
        subtitle: (qsTr("Nền tối AMOLED") + " (" + displayContent.formatHourText(bookManager.autoNightStartHour) + " - " + displayContent.formatHourText(bookManager.autoNightEndHour) + ")") + Retranslate.onLanguageChanged
        checked: bookManager.autoNightTheme
        showDivider: !bookManager.autoNightTheme
        onToggled: {
            bookManager.setAutoNightTheme(checked);
        }
    }

    Container {
        visible: bookManager.autoNightTheme
        horizontalAlignment: HorizontalAlignment.Fill
        background: bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF")

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            leftPadding: bookManager.dp(16)
            rightPadding: bookManager.dp(16)
            topPadding: bookManager.dp(6)
            bottomPadding: bookManager.dp(12)
            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

            // Start Hour Stepper
            Container {
                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                rightMargin: bookManager.dp(10)
                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                Label {
                    bottomMargin: bookManager.dp(6)
                    text: qsTr("Bắt đầu Tối") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.SmallText
                    textStyle.color: Color.create(bookManager.uiMuted)
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    Button {
                        text: "-"
                        preferredWidth: bookManager.dp(48)
                        preferredHeight: bookManager.dp(42)
                        onClicked: { bookManager.setAutoNightStartHour((bookManager.autoNightStartHour + 23) % 24); }
                    }
                    Label {
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        verticalAlignment: VerticalAlignment.Center
                        text: displayContent.formatHourText(bookManager.autoNightStartHour)
                        textStyle.base: SystemDefaults.TextStyles.BodyText
                        textStyle.fontWeight: FontWeight.W500
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiAccent)
                    }
                    Button {
                        text: "+"
                        preferredWidth: bookManager.dp(48)
                        preferredHeight: bookManager.dp(42)
                        onClicked: { bookManager.setAutoNightStartHour((bookManager.autoNightStartHour + 1) % 24); }
                    }
                }
            }

            // End Hour Stepper
            Container {
                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                leftMargin: bookManager.dp(10)
                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                Label {
                    bottomMargin: bookManager.dp(6)
                    text: qsTr("Kết thúc") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.SmallText
                    textStyle.color: Color.create(bookManager.uiMuted)
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    Button {
                        text: "-"
                        preferredWidth: bookManager.dp(48)
                        preferredHeight: bookManager.dp(42)
                        onClicked: { bookManager.setAutoNightEndHour((bookManager.autoNightEndHour + 23) % 24); }
                    }
                    Label {
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        verticalAlignment: VerticalAlignment.Center
                        text: displayContent.formatHourText(bookManager.autoNightEndHour)
                        textStyle.base: SystemDefaults.TextStyles.BodyText
                        textStyle.fontWeight: FontWeight.W500
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiAccent)
                    }
                    Button {
                        text: "+"
                        preferredWidth: bookManager.dp(48)
                        preferredHeight: bookManager.dp(42)
                        onClicked: { bookManager.setAutoNightEndHour((bookManager.autoNightEndHour + 1) % 24); }
                    }
                }
            }
        }

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            preferredHeight: 1
            background: Color.create(bookManager.appTheme === "dark" ? "#262626" : "#E0E0E0")
        }
    }

    // Per-Format Reader Screen Brightness
    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        background: bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF")
        leftPadding: bookManager.dp(16)
        rightPadding: bookManager.dp(16)
        topPadding: bookManager.dp(12)
        bottomPadding: bookManager.dp(12)
        layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }
            Label {
                text: (qsTr("Độ sáng màn hình đọc") + (bookManager.currentFormat !== "" ? (" (" + bookManager.currentFormat.toUpperCase() + ")") : "")) + Retranslate.onLanguageChanged
                textStyle.base: SystemDefaults.TextStyles.PrimaryText
                textStyle.color: Color.create(bookManager.uiInk)
                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
            }
            Label {
                text: bookManager.readerBrightness + "%"
                textStyle.base: SystemDefaults.TextStyles.BodyText
                textStyle.fontWeight: FontWeight.W500
                textStyle.color: Color.create(bookManager.uiAccent)
            }
        }

        Label {
            topMargin: bookManager.dp(2)
            text: qsTr("Lưu riêng theo từng định dạng") + Retranslate.onLanguageChanged
            textStyle.base: SystemDefaults.TextStyles.SubtitleText
            textStyle.color: Color.create(bookManager.uiMuted)
            multiline: true
        }

        Slider {
            id: settingsBrightnessSlider
            topMargin: bookManager.dp(6)
            horizontalAlignment: HorizontalAlignment.Fill
            fromValue: 20
            toValue: 100
            value: bookManager.readerBrightness
            onImmediateValueChanged: {
                var v = Math.round(immediateValue);
                if (v !== bookManager.readerBrightness) {
                    bookManager.setReaderBrightness(v);
                }
            }
        }
    }

    // =========================================================
    // Section 5: CĂN LỀ (cùng hàng với nút Đặt lại)
    // =========================================================
    Container {
        topMargin: bookManager.dp(10)
        horizontalAlignment: HorizontalAlignment.Fill
        preferredHeight: 1
        background: Color.create(bookManager.uiHairline)
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        background: Color.create(bookManager.uiSurface)
        leftPadding: bookManager.dp(16)
        rightPadding: bookManager.dp(16)
        topPadding: bookManager.dp(6)
        bottomPadding: bookManager.dp(6)
        layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

        Label {
            layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
            verticalAlignment: VerticalAlignment.Center
            text: qsTr("CĂN LỀ") + Retranslate.onLanguageChanged
            textStyle.base: SystemDefaults.TextStyles.SmallText
            textStyle.fontWeight: FontWeight.W500
            textStyle.color: Color.create(bookManager.uiMuted)
        }

        Button {
            verticalAlignment: VerticalAlignment.Center
            preferredHeight: bookManager.dp(34)
            minHeight: bookManager.dp(34)
            text: qsTr("Đặt lại") + Retranslate.onLanguageChanged
            onClicked: {
                bookManager.resetMargins();
            }
        }
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        preferredHeight: 1
        background: Color.create(bookManager.uiHairline)
    }

    SliderStepperRow {
        labelText: qsTr("Trên:") + Retranslate.onLanguageChanged
        unit: " px"
        compactLabel: true
        currentValue: bookManager.marginTop
        minValue: 0
        maxValue: 60
        step: 2
        showDivider: true
        onValueSelected: {
            bookManager.setMarginTop(newValue);
        }
    }

    SliderStepperRow {
        labelText: qsTr("Dưới:") + Retranslate.onLanguageChanged
        unit: " px"
        compactLabel: true
        currentValue: bookManager.marginBottom
        minValue: 0
        maxValue: 60
        step: 2
        showDivider: true
        onValueSelected: {
            bookManager.setMarginBottom(newValue);
        }
    }

    SliderStepperRow {
        labelText: qsTr("Trái:") + Retranslate.onLanguageChanged
        unit: " px"
        compactLabel: true
        currentValue: bookManager.marginLeft
        minValue: 0
        maxValue: 60
        step: 2
        showDivider: true
        onValueSelected: {
            bookManager.setMarginLeft(newValue);
        }
    }

    SliderStepperRow {
        labelText: qsTr("Phải:") + Retranslate.onLanguageChanged
        unit: " px"
        compactLabel: true
        currentValue: bookManager.marginRight
        minValue: 0
        maxValue: 60
        step: 2
        showDivider: false
        onValueSelected: {
            bookManager.setMarginRight(newValue);
        }
    }

    // =========================================================
    // Section 6: TÙY CHỌN PDF (khi đọc PDF nguyên bản)
    // =========================================================
    Container {
        visible: bookManager.isPdf && !bookManager.isPdfReflow
        horizontalAlignment: HorizontalAlignment.Fill
        topMargin: bookManager.dp(8)

        SectionHeader {
            title: qsTr("TÙY CHỌN PDF") + Retranslate.onLanguageChanged
        }

        ToggleableListItem {
            title: qsTr("Đảo màu trang") + Retranslate.onLanguageChanged
            subtitle: qsTr("Đảo nền tối cho trang PDF") + Retranslate.onLanguageChanged
            checked: bookManager.isPdfInverted
            onToggled: {
                if (checked !== bookManager.isPdfInverted) {
                    bookManager.togglePdfInvert();
                }
            }
        }

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            background: bookManager.appTheme === "dark" ? Color.create("#000000") : Color.create("#FFFFFF")
            leftPadding: bookManager.dp(16)
            rightPadding: bookManager.dp(16)
            topPadding: bookManager.dp(12)
            bottomPadding: bookManager.dp(12)
            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

            Label {
                text: qsTr("Xoay trang:") + Retranslate.onLanguageChanged
                verticalAlignment: VerticalAlignment.Center
                textStyle.base: SystemDefaults.TextStyles.PrimaryText
                textStyle.color: Color.create(bookManager.uiInk)
                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
            }

            Button {
                text: qsTr("Xoay 90°") + Retranslate.onLanguageChanged
                verticalAlignment: VerticalAlignment.Center
                onClicked: {
                    bookManager.rotatePdf();
                }
            }
        }
    }
}
