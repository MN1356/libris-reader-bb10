import bb.cascades 1.3
import bb.system 1.2

Page {
    id: readerPage

    property variant navPane: null
    property bool fullscreenMode: true
    property bool showDisplayHud: false
    property bool showThemePopup: false
    property bool showFontPopup: false
    property bool showLayoutPopup: false
    property bool isScrubSyncing: false
    property bool autoScrollActive: false
    property int autoScrollSpeed: 2
    property int autoScrollPageTickCounter: 0
    property bool isRendering: true
    property string selectedText: ""
    property string pendingSearchQuery: ""
    property int pendingSearchMatchIndex: -1
    property bool searchOverlayOpen: false
    property string activeOverlaySearchTerm: ""
    property string searchOverlayScope: "full"
    property int selectedSearchResultIdx: -1
    property int inPageCurrent: 0
    property int inPageTotal: 0
    property bool readingRulerEnabled: false
    property bool showShortcutsHelp: false
    property bool pdfLockHorizontal: false
    property real cbzZoomScale: 1.0
    property variant jumpHistory: []
    property variant activeSettingsSheet: null
    property bool _settingsSheetVisible: false

    function openSettingsSheet(toTts) {
        if (!activeSettingsSheet) {
            activeSettingsSheet = settingsSheetDef.createObject(readerPage);
            activeSettingsSheet.closed.connect(function() {
                readerPage._settingsSheetVisible = false;
                readerRootContainer.requestFocus();
            });
        }
        _settingsSheetVisible = true;
        if (toTts && activeSettingsSheet.openToTts) {
            activeSettingsSheet.openToTts();
        } else {
            activeSettingsSheet.open();
        }
    }

    property variant _bookDetailSheet: null
    property variant _tocSheet: null
    property variant _dictSheet: null
    property variant _pdfOcrTextSheet: null
    property variant _highlightSheet: null
    property variant _highlightNoteSheet: null
    property bool _isClosing: false
    property bool _activated: false
    property bool _noteSheetVisible: false
    property bool _dictSheetVisible: false
    property double _htmlLoadT0: 0

    function getBookDetailSheet() {
        if (!_bookDetailSheet) {
            _bookDetailSheet = bookDetailSheetDef.createObject(readerPage);
            _bookDetailSheet.hideReadButton = true;
            _bookDetailSheet.closed.connect(function() { readerRootContainer.requestFocus(); });
        }
        return _bookDetailSheet;
    }

    function getTocSheet() {
        bookManager.ensureTocResolved();
        if (!_tocSheet) {
            _tocSheet = tocSheetDef.createObject(readerPage);
            _tocSheet.closed.connect(function() { readerRootContainer.requestFocus(); });
        }
        return _tocSheet;
    }

    function getDictSheet() {
        if (!_dictSheet) {
            _dictSheet = dictSheetDef.createObject(readerPage);
            _dictSheet.opened.connect(function() { readerPage._dictSheetVisible = true; });
            _dictSheet.closed.connect(function() { readerPage._dictSheetVisible = false; readerRootContainer.requestFocus(); });
        }
        return _dictSheet;
    }

    function getPdfOcrTextSheet() {
        if (!_pdfOcrTextSheet) {
            _pdfOcrTextSheet = pdfOcrTextSheetDef.createObject(readerPage);
            _pdfOcrTextSheet.closed.connect(function() { if (!readerPage._dictSheetVisible) readerRootContainer.requestFocus(); });
            _pdfOcrTextSheet.switchToReflowRequested.connect(function() { bookManager.setIsPdfReflow(true); });
            _pdfOcrTextSheet.lookupRequested.connect(function(word) { readerPage._dictSheetVisible = true; readerPage.getDictSheet().openWithWord(word); });
            _pdfOcrTextSheet.translateRequested.connect(function(text) { readerPage._dictSheetVisible = true; readerPage.getDictSheet().openWithSentence(text); });
        }
        return _pdfOcrTextSheet;
    }

    function getHighlightSheet() {
        if (!_highlightSheet) {
            _highlightSheet = highlightSheetDef.createObject(readerPage);
            _highlightSheet.closed.connect(function() { if (!readerPage._noteSheetVisible) readerRootContainer.requestFocus(); });
            _highlightSheet.highlightJumpRequested.connect(function(highlightId) {
                readerPage.pushJumpHistory();
                webView.evaluateJavaScript("if (typeof scrollToHighlight === 'function') scrollToHighlight(" + JSON.stringify(highlightId) + ");");
            });
            _highlightSheet.editNoteRequested.connect(function(highlightId, text, note, color, bookTitle) {
                readerPage._noteSheetVisible = true;
                readerPage.getHighlightNoteSheet().openForHighlight(highlightId, text, note, color, bookTitle, "");
            });
        }
        return _highlightSheet;
    }

    function getHighlightNoteSheet() {
        if (!_highlightNoteSheet) {
            _highlightNoteSheet = highlightNoteSheetDef.createObject(readerPage);
            _highlightNoteSheet.closed.connect(function() { readerPage._noteSheetVisible = false; readerRootContainer.requestFocus(); });
            _highlightNoteSheet.savedCallback.connect(function(highlightId, note, color) {
                if (bookManager.isPdf && !bookManager.isPdfReflow) {
                    pdfScrollView.refreshPdfHighlights();
                } else {
                    var hlJson = JSON.stringify(highlightId);
                    webView.evaluateJavaScript("(function(){ var hlId = " + hlJson + "; var els = document.querySelectorAll('mark[data-hl-id]'); for (var i = 0; i < els.length; i++) { if (els[i].getAttribute('data-hl-id') === hlId) { els[i].className = 'libris-highlight libris-hl-' + " + JSON.stringify(color) + "; els[i].setAttribute('data-hl-note', " + JSON.stringify(note) + "); } } if (typeof savedChapterHighlights !== 'undefined' && savedChapterHighlights) { for (var j = 0; j < savedChapterHighlights.length; j++) { if (savedChapterHighlights[j] && savedChapterHighlights[j].id === hlId) { savedChapterHighlights[j].color = " + JSON.stringify(color) + "; savedChapterHighlights[j].note = " + JSON.stringify(note) + "; } } } })();");
                }
            });
            _highlightNoteSheet.deletedCallback.connect(function(highlightId) {
                webView.evaluateJavaScript("if (typeof removeHighlightFromDom === 'function') removeHighlightFromDom(" + JSON.stringify(highlightId) + ");");
            });
        }
        return _highlightNoteSheet;
    }

    function safeDecodeUri(raw) {
        try {
            return decodeURIComponent(raw);
        } catch (e) {
            return raw;
        }
    }

    function pushJumpHistory() {
        var ch = bookManager.currentChapterIndex;
        var pg = bookManager.currentPageInChapter;
        var arr = jumpHistory ? jumpHistory.slice(0) : [];
        if (arr.length > 0) {
            var top = arr[arr.length - 1];
            if (top.chapter === ch && top.page === pg) return;
        }
        arr.push({ chapter: ch, page: pg });
        if (arr.length > 20) arr.shift();
        jumpHistory = arr;
    }

    function jumpBack() {
        var arr = jumpHistory ? jumpHistory.slice(0) : [];
        if (arr.length === 0) {
            readerToast.body = qsTr("Chưa có vị trí trước đó");
            readerToast.show();
            return;
        }
        var target = arr.pop();
        jumpHistory = arr;
        if (target.chapter !== bookManager.currentChapterIndex) {
            bookManager.goToChapter(target.chapter);
        } else if (!bookManager.isPdf || bookManager.isPdfReflow) {
            webView.evaluateJavaScript("if (typeof goToPage === 'function') goToPage(" + target.page + ");");
        }
        readerToast.body = qsTr("Đã quay lại vị trí trước");
        readerToast.show();
    }

    onFullscreenModeChanged: {
        if (fullscreenMode) {
            showDisplayHud = false;
            showThemePopup = false;
            showFontPopup = false;
            showLayoutPopup = false;
        }
        webView.evaluateJavaScript("window.isChromeVisible = " + (!fullscreenMode) + ";");
    }

    onShowDisplayHudChanged: {
        if (!showDisplayHud) {
            showThemePopup = false;
            showFontPopup = false;
            showLayoutPopup = false;
        }
    }

    function syncScrubberFromBookManager() {
        readerPage.isScrubSyncing = true;
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            pageScrubberSlider.toValue = Math.max(2, bookManager.totalChapters);
            pageScrubberSlider.value = Math.max(1, Math.min(pageScrubberSlider.toValue, bookManager.currentChapterIndex));
        } else {
            pageScrubberSlider.toValue = Math.max(2, bookManager.totalPagesInChapter);
            pageScrubberSlider.value = Math.max(1, Math.min(pageScrubberSlider.toValue, bookManager.currentPageInChapter));
        }
        readerPage.isScrubSyncing = false;
    }

    property bool fontListDirty: true
    property variant _hudFontOptions: []

    function markFontListDirty() {
        fontListDirty = true;
    }

    function syncHudFontSelection() {
        var cur = bookManager.fontFamily || "sans";
        hudFontDropDown.isSyncing = true;
        for (var i = 0; i < _hudFontOptions.length; ++i) {
            var opt = _hudFontOptions[i];
            if (opt) {
                var want = (opt.value === cur || (opt.value === "sans" && cur === ""));
                if (want) {
                    hudFontDropDown.setSelectedOption(opt);
                    break;
                }
            }
        }
        hudFontDropDown.isSyncing = false;
    }

    function rebuildFontList() {
        if (!fontListDirty && _hudFontOptions.length > 0) {
            syncHudFontSelection();
            return;
        }
        hudFontDropDown.isSyncing = true;
        hudFontDropDown.removeAll();
        var items = [
            { name: qsTr("Mặc định (Slate Pro)"), value: "sans" },
            { name: "Georgia", value: "serif" },
            { name: "Garamond", value: "garamond" },
            { name: "Times New Roman", value: "times" },
            { name: "Courier New", value: "monospace" },
            { name: qsTr("Nguyên bản sách"), value: "original" }
        ];
        var customs = bookManager.customFonts;
        for (var i = 0; i < customs.length; ++i) {
            if (customs[i] && customs[i].value) {
                items.push({ name: customs[i].name, value: customs[i].value });
            }
        }
        var cur = bookManager.fontFamily;
        var built = [];
        for (var j = 0; j < items.length; ++j) {
            var opt = hudFontOptionDef.createObject();
            if (!opt) continue;
            opt.text = items[j].name;
            opt.value = items[j].value;
            opt.selected = (items[j].value === cur || (items[j].value === "sans" && cur === ""));
            hudFontDropDown.add(opt);
            built.push(opt);
        }
        _hudFontOptions = built;
        fontListDirty = false;
        hudFontDropDown.isSyncing = false;
    }

    onShowFontPopupChanged: {
        if (showFontPopup) { rebuildFontList(); }
    }

    function cycleFontFamily() {
        var order = ["sans", "serif", "garamond", "times", "monospace", "original"];
        var customs = bookManager.customFonts;
        for (var i = 0; i < customs.length; ++i) {
            if (customs[i] && customs[i].value) {
                order.push(customs[i].value);
            }
        }
        var idx = order.indexOf(bookManager.fontFamily);
        var next = order[(idx + 1) % order.length];
        bookManager.setFontFamily(next);
    }

    function toggleAutoScroll() {
        if (!autoScrollActive && ((bookManager.isPdf && !bookManager.isPdfReflow) || bookManager.readingMode !== "scroll")) {
            return;
        }
        autoScrollActive = !autoScrollActive;
        autoScrollPageTickCounter = 0;
        if (autoScrollActive) {
            if (ttsManager.active) {
                ttsManager.stop();
            }
            autoScrollTimer.start();
        } else {
            autoScrollTimer.stop();
        }
    }

    function dismissOpeningBook() {
        if (_isClosing) {
            return;
        }
        _isClosing = true;
        readerPage.isRendering = false;
        bookManager.setIsLoadingBook(false);
        bookManager.stopWatchdog();
        bookManager.prepareCloseReader();
        cleanup();
        if (ttsManager.active) {
            ttsManager.stop();
        }
        if (navPane && navPane.count() > 1 && navPane.top === readerPage) {
            navPane.pop();
        }
    }

    actionBarVisibility: (fullscreenMode || searchOverlayOpen) ? ChromeVisibility.Hidden : ChromeVisibility.Visible

    function toggleFullscreen() {
        fullscreenMode = !fullscreenMode;
    }

    titleBar: TitleBar {
        kind: TitleBarKind.FreeForm
        appearance: TitleBarAppearance.Plain
        scrollBehavior: TitleBarScrollBehavior.Sticky
        visibility: readerPage.fullscreenMode ? ChromeVisibility.Hidden : ChromeVisibility.Visible

        kindProperties: FreeFormTitleBarKindProperties {
            expandableArea {
                indicatorVisibility: TitleBarExpandableAreaIndicatorVisibility.Hidden
            }
            Container {
                layout: StackLayout {
                    orientation: LayoutOrientation.LeftToRight
                }
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                minHeight: bookManager.dp(64)
                preferredHeight: bookManager.dp(68)
                leftPadding: 0
                rightPadding: 0
                topPadding: 0
                bottomPadding: 0
                background: bookManager.appTheme === "dark" ? Color.create("#121212") : Color.create(bookManager.uiCard)

                // 1. Back Button to exit reader (compact icon, generous touch area + instant visual press)
                Container {
                    id: backButtonContainer
                    property bool _pressed: false
                    preferredWidth: bookManager.dp(96)
                    minWidth: bookManager.dp(88)
                    verticalAlignment: VerticalAlignment.Fill
                    focusPolicy: FocusPolicy.Touch
                    background: _pressed ? Color.create(bookManager.uiActive) : Color.Transparent
                    layout: DockLayout {}
                    onTouch: {
                        if (event.isDown()) {
                            _pressed = true;
                        } else if (event.isCancel()) {
                            _pressed = false;
                        } else if (event.isUp()) {
                            var wasPressed = _pressed;
                            _pressed = false;
                            if (wasPressed && event.localX >= -24 && event.localX <= backButtonContainer.preferredWidth + 24 &&
                                event.localY >= -24 && event.localY <= 120) {
                                dismissOpeningBook();
                            }
                        }
                    }

                    ImageView {
                        accessibility.name: qsTr("Quay lại") + Retranslate.onLanguageChanged
                        horizontalAlignment: HorizontalAlignment.Center
                        verticalAlignment: VerticalAlignment.Center
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_previous.png" : "asset:///icons/ic_previous_dark.png"
                        preferredWidth: bookManager.dp(34)
                        preferredHeight: bookManager.dp(34)
                        scalingMethod: ScalingMethod.AspectFit
                    }
                }

                // 2. Vertical Divider separating Back button from Book Title
                Container {
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: 2
                    preferredHeight: 44
                    background: Color.create(bookManager.uiHairline)
                }

                // 3. Clickable Book Title area navigating to Book Information
                // Centered horizontally across the entire remaining area from divider to right edge
                Container {
                    verticalAlignment: VerticalAlignment.Fill
                    horizontalAlignment: HorizontalAlignment.Fill
                    layoutProperties: StackLayoutProperties {
                        spaceQuota: 1.0
                    }
                    leftPadding: 14
                    rightPadding: 14
                    layout: DockLayout {}

                    gestureHandlers: [
                        TapHandler {
                            onTapped: {
                                readerPage.getBookDetailSheet().open();
                            }
                        }
                    ]

                    Label {
                        horizontalAlignment: HorizontalAlignment.Center
                        verticalAlignment: VerticalAlignment.Center
                        text: bookManager.currentBookTitle
                        textStyle.base: SystemDefaults.TextStyles.TitleText
                        textStyle.fontWeight: FontWeight.W300
                        textStyle.textAlign: TextAlign.Center
                        textStyle.color: Color.create(bookManager.uiInk)
                        autoSize.maxLineCount: 1
                    }
                }

                // 4. Vertical Divider separating Book Title from Search button
                Container {
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: 2
                    preferredHeight: 44
                    background: Color.create(bookManager.uiHairline)
                }

                // 5. Search Button right beside the Book Title (compact icon, prefills selected text if any)
                Container {
                    preferredWidth: bookManager.dp(70)
                    minWidth: bookManager.dp(60)
                    verticalAlignment: VerticalAlignment.Fill
                    focusPolicy: FocusPolicy.Touch
                    layout: DockLayout {}
                    gestureHandlers: [
                        TapHandler {
                            onTapped: {
                                if (readerPage.searchOverlayOpen) {
                                    readerPage.closeSearchOverlay();
                                } else {
                                    readerPage.openSearchOverlay(readerPage.selectedText);
                                }
                            }
                        }
                    ]

                    ImageView {
                        accessibility.name: qsTr("Tìm kiếm") + Retranslate.onLanguageChanged
                        horizontalAlignment: HorizontalAlignment.Center
                        verticalAlignment: VerticalAlignment.Center
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_search.png" : "asset:///icons/ic_search_dark.png"
                        preferredWidth: bookManager.dp(34)
                        preferredHeight: bookManager.dp(34)
                        scalingMethod: ScalingMethod.AspectFit
                    }
                }
            }
        }
    }

    Container {
        id: readerRootContainer
        layout: StackLayout {
            orientation: LayoutOrientation.TopToBottom
        }
        background: bookManager.theme == "dark" ? Color.create("#000000") : 
                    (bookManager.theme == "sepia" ? Color.create("#F4ECD8") : Color.create("#FFFFFF"))

        // Programmatic requestFocus() still routes Q10/Classic/Passport keys here,
        // without triggering BB10's primaryColor focus-highlight tint over the reader.
        focusPolicy: FocusPolicy.None
        inputRoute.primaryKeyTarget: true

        Container {
            visible: !readerPage.fullscreenMode
            horizontalAlignment: HorizontalAlignment.Fill
            preferredHeight: 1
            background: bookManager.appTheme === "dark" ? Color.create("#2A251E") : Color.create("#C5BFB4")
        }

        property real kbdTouchStartY: 0
        property real kbdTouchStartX: 0
        property real kbdTouchLastY: 0
        property real kbdTouchLastX: 0
        property real kbdTouchAccumY: 0
        property real kbdTouchAccumX: 0
        property real lastPageTurnTime: 0
        property bool kbdPageTurnedInGesture: false

        property real lastKbdTouchTime: 0
        property real lastKbdTouchX: 0
        property real lastKbdTouchY: 0
        property int lastKbdTouchType: -1
        property int lastKbdFingerId: -1
        property int kbdF0Id: -1
        property real kbdF0X: 0
        property real kbdF0Y: 0
        property real kbdF0StartX: 0
        property real kbdF0StartY: 0
        property int kbdF1Id: -1
        property real kbdF1X: 0
        property real kbdF1Y: 0
        property real kbdF1StartX: 0
        property real kbdF1StartY: 0
        property int kbdPrimaryId: -1
        property bool kbdPinchConfirmed: false
        property real kbdPinchStartDist: 0
        property int kbdPinchStartFontSize: 18
        property real kbdPinchStartScale: 1.0
        property real kbdPinchLastScale: 1.0
        property real kbdPinchCenterX: 0
        property real kbdPinchCenterY: 0
        property real kbdPinchCooldownUntil: 0
        property real kbdVelocityX: 0
        property real kbdVelocityY: 0
        property real kbdLastMoveTime: 0

        property real pendingScrollDelta: 0
        property real lastTrackpadTime: 0
        property real lastTrackpadDy: 0
        property real lastTrackpadDx: 0
        property bool lastTrackpadIsMove: false
        property real tpAccumY: 0
        property real tpAccumX: 0
        property bool tpPageTurned: false
        property real kbdSearchAccumY: 0
        property real tpSearchAccumY: 0
        property real lastSearchNavTime: 0

        attachedObjects: [
            Timer {
                id: overlaySearchDebounceTimer
                interval: 180
                repeat: false
                onTriggered: {
                    readerPage.executeOverlaySearch();
                }
            },
            Timer {
                id: inertiaTimer
                interval: 16
                repeat: true
                onTriggered: {
                    if (readerPage.isZoomedPanActive()) {
                        if (Math.abs(readerRootContainer.kbdVelocityX) < 0.04 &&
                            Math.abs(readerRootContainer.kbdVelocityY) < 0.04) {
                            inertiaTimer.stop();
                            readerRootContainer.kbdVelocityX = 0;
                            readerRootContainer.kbdVelocityY = 0;
                            return;
                        }
                        readerPage.panZoomedByKeyboardDelta(
                            -readerRootContainer.kbdVelocityX * 16,
                            -readerRootContainer.kbdVelocityY * 16
                        );
                        readerRootContainer.kbdVelocityX *= 0.92;
                        readerRootContainer.kbdVelocityY *= 0.92;
                        return;
                    }
                    var pdfScrollMode = (bookManager.isPdf && !bookManager.isPdfReflow);
                    if (Math.abs(readerRootContainer.kbdVelocityY) < (pdfScrollMode ? 0.03 : 0.04)) {
                        inertiaTimer.stop();
                        readerRootContainer.kbdVelocityX = 0;
                        readerRootContainer.kbdVelocityY = 0;
                        return;
                    }
                    var mult = pdfScrollMode ? 1.15 : 0.35;
                    var step = readerRootContainer.kbdVelocityY * 16 * mult;
                    readerPage.scrollByDelta(step);
                    readerRootContainer.kbdVelocityY *= (pdfScrollMode ? 0.93 : 0.86);
                }
            },
            Timer {
                id: initialFocusTimer
                interval: 200
                repeat: false
                onTriggered: {
                    if (!readerPage._settingsSheetVisible && !readerPage._noteSheetVisible && !readerPage._dictSheetVisible) readerRootContainer.requestFocus();
                }
            },
            Timer {
                id: initialHtmlLoadTimer
                interval: 1
                repeat: false
                onTriggered: {
                    if (!readerPage._isClosing && (!bookManager.isPdf || bookManager.isPdfReflow)) {
                        readerPage._htmlLoadT0 = Date.now();
                        webView.html = bookManager.currentContent;
                    }
                }
            },
            Timer {
                id: autoScrollTimer
                interval: 60
                repeat: true
                onTriggered: {
                    if (!readerPage.autoScrollActive || ttsManager.active) {
                        autoScrollTimer.stop();
                        return;
                    }
                    var spd = Math.max(1, Math.min(5, readerPage.autoScrollSpeed));
                    if ((!bookManager.isPdf || bookManager.isPdfReflow) && bookManager.readingMode === "scroll") {
                        var pxSteps = [1.2, 2.2, 3.5, 5.2, 7.5];
                        readerPage.scrollByDelta(pxSteps[spd - 1]);
                    } else {
                        readerPage.autoScrollPageTickCounter++;
                        var tickThresholds = [300, 215, 150, 100, 66]; // ~18s, 13s, 9s, 6s, 4s
                        if (readerPage.autoScrollPageTickCounter >= tickThresholds[spd - 1]) {
                            readerPage.autoScrollPageTickCounter = 0;
                            readerPage.turnNext();
                        }
                    }
                }
            }
        ]

        eventHandlers: [
            TouchKeyboardHandler {
                onTouch: { readerPage.handleKbdTouch(event); }
            },
            TrackpadHandler {
                consumeTrackpadEvents: ConsumeTrackpadEvent.Any
                onTrackpad: { readerPage.handleTrackpad(event); }
            },
            NavigationHandler {
                consumeNavigationEvents: ConsumeNavigationEvent.Any
                onNavigation: { readerPage.handleNavigation(event); }
            }
        ]
        keyListeners: [
            KeyListener {
                onKeyPressed: { readerPage.handleHardwareKey(event); }
            }
        ]

        // --- Reading Viewport Area (Takes all available space above footer) ---
        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            verticalAlignment: VerticalAlignment.Fill
            layoutProperties: StackLayoutProperties {
                spaceQuota: 1.0
            }
            layout: DockLayout {}

            // View 1: EPUB / TXT / FB2 / PDF Reflow (Direct viewport-constrained WebView)
            Container {
                id: webContainer
                visible: !bookManager.isPdf || bookManager.isPdfReflow
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                layout: DockLayout {}

                attachedObjects: [
                    LayoutUpdateHandler {
                        id: webLayoutHandler
                        onLayoutFrameChanged: {
                            if (layoutFrame.height > 0) {
                                webView.preferredHeight = layoutFrame.height;
                            }
                            if (layoutFrame.width > 0) {
                                webView.preferredWidth = layoutFrame.width;
                            }
                        }
                    }
                ]

                WebView {
                    id: webView
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Fill
                    preferredWidth: bookManager.screenWidth > 0 ? bookManager.screenWidth : 720
                    minWidth: 320
                    minHeight: 240
                    settings.defaultFontSize: bookManager.fontSize
                    settings.zoomToFitEnabled: false
                    focusPolicy: FocusPolicy.Touch

                    onTouch: {
                        // Do NOT steal focus from WebView while text is selected or touch is active,
                        // otherwise BB10 WebKit hides the adjustable selection cursor handles.
                        if (event.isUp() && readerPage.selectedText === "" && !readerPage.searchOverlayOpen) {
                            readerRootContainer.requestFocus();
                        }
                    }

                    onNavigationRequested: {
                        if (request.navigationType === WebNavigationType.LinkClicked) {
                            request.action = WebNavigationRequestAction.Ignore;
                            var navUrl = "" + request.url;
                            if (navUrl.indexOf("http://") === 0 || navUrl.indexOf("https://") === 0 || navUrl.indexOf("mailto:") === 0) {
                                Qt.openUrlExternally(navUrl);
                            } else if (navUrl !== "" && navUrl !== "about:blank") {
                                bookManager.openInternalLink(navUrl, "");
                            }
                        }
                    }

                    onLoadingChanged: {
                        if (loadRequest.status === WebLoadStatus.Started) {
                            readerPage.cbzZoomScale = 1.0;
                        } else if (loadRequest.status === WebLoadStatus.Failed) {
                            readerPage._htmlLoadT0 = 0;
                            readerPage.isRendering = false;
                            bookManager.setIsLoadingBook(false);
                            bookManager.stopWatchdog();
                        } else if (loadRequest.status === WebLoadStatus.Succeeded) {
                            readerPage._htmlLoadT0 = 0;
                            readerPage.isRendering = false;
                            bookManager.setIsLoadingBook(false);
                            bookManager.stopWatchdog();
                            readerRootContainer.requestFocus();
                            if (bookManager.bionicReading) {
                                applyBionicLive();
                            }
                            var pendingHl = bookManager.consumePendingHighlightId();
                            var pendingAnc = bookManager.consumePendingScrollAnchor();
                            var initJs = "window.isChromeVisible = " + (!readerPage.fullscreenMode) + "; ";
                            if (pendingHl && pendingHl !== "") {
                                var escHl = JSON.stringify(pendingHl);
                                initJs += "if (typeof scrollToHighlight === 'function') { scrollToHighlight(" + escHl + "); setTimeout(function() { scrollToHighlight(" + escHl + "); }, 120); setTimeout(function() { scrollToHighlight(" + escHl + "); }, 320); }";
                            } else if (pendingAnc && pendingAnc !== "") {
                                var escAnc = JSON.stringify(pendingAnc);
                                initJs += "if (typeof scrollToAnchor === 'function') scrollToAnchor(" + escAnc + ");";
                            } else {
                                initJs += "if (typeof readingMode !== 'undefined' && readingMode === 'scroll') { if (typeof savedTargetScroll !== 'undefined' && savedTargetScroll > 0) { var vp = document.getElementById('reader-viewport'); if (vp) vp.scrollTop = savedTargetScroll; if (typeof updatePageInfo === 'function') updatePageInfo(); } else if (typeof savedTargetPage !== 'undefined' && savedTargetPage > 1 && typeof goToPage === 'function') { goToPage(savedTargetPage); } else if (typeof updatePageInfo === 'function') { updatePageInfo(); } } else { if (typeof savedTargetPage !== 'undefined' && savedTargetPage > 1 && typeof goToPage === 'function') { goToPage(savedTargetPage); } else if (typeof savedTargetScroll !== 'undefined' && savedTargetScroll > 0) { var vp = document.getElementById('reader-viewport'); var h = window.innerHeight || (vp ? vp.clientHeight : 0) || 720; var p = Math.floor(savedTargetScroll / h) + 1; if (typeof goToPage === 'function') goToPage(p); } else if (typeof updatePageInfo === 'function') { updatePageInfo(); } }";
                            }
                            webView.evaluateJavaScript(initJs);
                            if (readerPage.pendingSearchQuery !== "") {
                                var qPending = readerPage.pendingSearchQuery;
                                var idxPending = readerPage.pendingSearchMatchIndex;
                                readerPage.pendingSearchQuery = "";
                                readerPage.pendingSearchMatchIndex = -1;
                                var escQ = JSON.stringify(qPending);
                                var searchJs = "if (typeof searchInPage === 'function') { searchInPage(" + escQ + ", false); ";
                                if (idxPending >= 0) {
                                    searchJs += "if (typeof jumpToMatch === 'function') jumpToMatch(" + idxPending + "); ";
                                }
                                searchJs += "}";
                                webView.evaluateJavaScript(searchJs);
                            }
                            if (ttsManager.active && ttsManager.currentSentenceText !== "") {
                                webView.evaluateJavaScript("if (typeof highlightTtsSentence === 'function') highlightTtsSentence(" + JSON.stringify(ttsManager.currentSentenceText) + ");");
                            }
                        }
                    }

                    onMessageReceived: {
                        var str = "" + message.data;
                        if (str === "nextChapter") {
                            bookManager.nextChapter();
                        } else if (str === "prevChapter") {
                            bookManager.prevChapter();
                        } else if (str === "showChrome") {
                            readerPage.fullscreenMode = false;
                            readerPage.selectedText = "";
                            webView.evaluateJavaScript("if (window.getSelection && window.getSelection().removeAllRanges) window.getSelection().removeAllRanges();");
                        } else if (str === "hideChrome") {
                            readerPage.fullscreenMode = true;
                            readerPage.selectedText = "";
                            readerRootContainer.requestFocus();
                        } else if (str === "toggleChrome") {
                            readerPage.toggleFullscreen();
                            readerPage.selectedText = "";
                            readerRootContainer.requestFocus();
                            webView.evaluateJavaScript("if (window.getSelection && window.getSelection().removeAllRanges) window.getSelection().removeAllRanges(); var b = document.getElementById('libris-selection-bubble'); if (b) b.style.display = 'none';");
                        } else if (str.indexOf("pageInfo:") === 0) {
                            var parts = str.split(":");
                            if (parts.length >= 3) {
                                var cur = parseInt(parts[1]);
                                var tot = parseInt(parts[2]);
                                var scr = parts.length >= 4 ? parseInt(parts[3]) : 0;
                                bookManager.setPagePosition(cur, tot, scr);
                            }
                        } else if (str.indexOf("textSelected:") === 0) {
                            var rawText = str.substr(13);
                            if (rawText.length > 0) {
                                readerPage.selectedText = readerPage.safeDecodeUri(rawText);
                            } else {
                                readerPage.selectedText = "";
                                if (!readerPage.searchOverlayOpen) {
                                    readerRootContainer.requestFocus();
                                }
                            }
                        } else if (str.indexOf("copyText:") === 0) {
                            var rawText = str.substr(9);
                            if (rawText.length > 0) {
                                var txt = readerPage.safeDecodeUri(rawText);
                                bookManager.copyText(txt);
                            }
                        } else if (str.indexOf("speakText:") === 0) {
                            var rawText = str.substr(10);
                            if (rawText.length > 0) {
                                var txt = readerPage.safeDecodeUri(rawText);
                                ttsManager.startWithText(txt, "", false);
                            }
                        } else if (str.indexOf("lookupWord:") === 0) {
                            var rawText = str.substr(11);
                            if (rawText.length > 0) {
                                var txt = readerPage.safeDecodeUri(rawText);
                                readerPage.getDictSheet().openWithWord(txt);
                            }
                        } else if (str.indexOf("translateSentence:") === 0) {
                            var rawText = str.substr(18);
                            if (rawText.length > 0) {
                                var txt = readerPage.safeDecodeUri(rawText);
                                readerPage.getDictSheet().openWithSentence(txt);
                            }
                        } else if (str.indexOf("searchKeyword:") === 0) {
                            var rawText = str.substr(14);
                            if (rawText.length > 0) {
                                var txt = readerPage.safeDecodeUri(rawText);
                                readerPage.openSearchOverlay(txt);
                            }
                        } else if (str.indexOf("searchStats:") === 0) {
                            var sParts = str.split(":");
                            if (sParts.length >= 3) {
                                readerPage.inPageCurrent = parseInt(sParts[1]);
                                readerPage.inPageTotal = parseInt(sParts[2]);
                            }
                        } else if (str.indexOf("requestHighlight:") === 0) {
                            var rawHl = str.substr(17);
                            if (rawHl.length > 0) {
                                var txtHl = readerPage.safeDecodeUri(rawHl);
                                var newHlId = bookManager.addHighlight(txtHl, "", "yellow");
                                webView.evaluateJavaScript("if (typeof highlightTextInContainer === 'function') highlightTextInContainer(document.getElementById('reader-viewport') || document.body, " + JSON.stringify(txtHl) + ", " + JSON.stringify(newHlId) + ", 'yellow', '');");
                                readerPage.getHighlightNoteSheet().openForHighlight(newHlId, txtHl, "", "yellow");
                            }
                        } else if (str.indexOf("clickedHighlight:") === 0) {
                            var clickHlId = str.substr(17);
                            var hlObj = bookManager.getHighlight(clickHlId);
                            if (hlObj && hlObj.id) {
                                readerPage.getHighlightNoteSheet().openForHighlight(hlObj.id, hlObj.text, hlObj.note, hlObj.color);
                            }
                        } else if (str.indexOf("showFootnote:") === 0) {
                            var fnPayload = str.substr(13);
                            var fnColon = fnPayload.indexOf(":");
                            if (fnColon !== -1) {
                                var fnTitle = readerPage.safeDecodeUri(fnPayload.substring(0, fnColon));
                                var fnBody = readerPage.safeDecodeUri(fnPayload.substring(fnColon + 1));
                                footnoteOverlayContainer.footnoteTitle = fnTitle.length > 0 ? fnTitle : qsTr("Chú thích");
                                footnoteOverlayContainer.footnoteBody = fnBody;
                                footnoteOverlayContainer.visible = true;
                            }
                        } else if (str.indexOf("openInternalLink:") === 0) {
                            var linkPayload = str.substr(17);
                            var linkColon = linkPayload.indexOf(":");
                            if (linkColon !== -1) {
                                var linkHref = readerPage.safeDecodeUri(linkPayload.substring(0, linkColon));
                                var linkTitle = readerPage.safeDecodeUri(linkPayload.substring(linkColon + 1));
                                bookManager.openInternalLink(linkHref, linkTitle);
                            } else {
                                bookManager.openInternalLink(readerPage.safeDecodeUri(linkPayload), "");
                            }
                        } else if (str.indexOf("openExternalUrl:") === 0) {
                            var extUrl = readerPage.safeDecodeUri(str.substr(16)).trim();
                            var extLower = extUrl.toLowerCase();
                            if (extLower.indexOf("http://") === 0 || extLower.indexOf("https://") === 0 || extLower.indexOf("mailto:") === 0) {
                                Qt.openUrlExternally(extUrl);
                            }
                        }
                    }
                }
            }

            // View 2: Unified PDF & DJVU Continuous Stream + Inline Pinch/Pan Zoom
            Container {
                id: pdfZoomStage
                visible: bookManager.isPdf && !bookManager.isPdfReflow
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                clipContentToBounds: true
                layout: DockLayout {}

                onTouch: {
                    if (pdfScrollView.gpuZoomScale > 1.01 && !pdfScrollView.pinchActive && !pdfScrollView.selectModeActive) {
                        if (event.isDown()) {
                            pdfScrollView.gpuPanDragging = true;
                            pdfScrollView.gpuPanLastX = event.localX;
                            pdfScrollView.gpuPanLastY = event.localY;
                        } else if (event.isMove() && pdfScrollView.gpuPanDragging) {
                            var dx = event.localX - pdfScrollView.gpuPanLastX;
                            var dy = event.localY - pdfScrollView.gpuPanLastY;
                            pdfScrollView.gpuPanLastX = event.localX;
                            pdfScrollView.gpuPanLastY = event.localY;
                            pdfScrollView.panGpuBy(dx, dy);
                        } else if (event.isUp() || event.isCancel()) {
                            pdfScrollView.gpuPanDragging = false;
                        }
                    }
                }

                gestureHandlers: [
                    PinchHandler {
                        onPinchStarted: {
                            pdfScrollView.lastPinchTime = new Date().getTime();
                            pdfScrollView.pinchActive = true;
                            pdfScrollView.gpuPanDragging = false;
                            pdfTapTimer.stop();
                            pdfScrollView.lastPdfTapTime = 0;
                            pdfScrollView.pinchStartScale = pdfScrollView.gpuZoomScale;
                            pdfScrollView.pinchStartTx = pdfScrollView.gpuTx;
                            pdfScrollView.pinchStartTy = pdfScrollView.gpuTy;
                            pdfScrollView.pinchStartMidX = event.midPointX;
                            pdfScrollView.pinchStartMidY = event.midPointY;
                        }
                        onPinchUpdated: {
                            pdfScrollView.lastPinchTime = new Date().getTime();
                            var s0 = Math.max(1.0, pdfScrollView.pinchStartScale);
                            var s = Math.max(1.0, Math.min(5.0, s0 * event.pinchRatio));
                            var r = s / s0;
                            var vp = pdfScrollView.viewportSize();
                            var halfW = vp.w * 0.5;
                            var halfH = vp.h * 0.5;
                            var maxTx = halfW * (s - 1.0);
                            var maxTy = halfH * (s - 1.0);
                            var tx = Math.max(-maxTx, Math.min(maxTx, event.midPointX - halfW - (pdfScrollView.pinchStartMidX - halfW - pdfScrollView.pinchStartTx) * r));
                            var ty = Math.max(-maxTy, Math.min(maxTy, event.midPointY - halfH - (pdfScrollView.pinchStartMidY - halfH - pdfScrollView.pinchStartTy) * r));
                            pdfScrollView.gpuZoomScale = s;
                            pdfScrollView.gpuTx = tx;
                            pdfScrollView.gpuTy = ty;
                            pdfScrollView.scaleX = s;
                            pdfScrollView.scaleY = s;
                            pdfScrollView.translationX = tx;
                            pdfScrollView.translationY = ty;
                        }
                        onPinchEnded: {
                            pdfScrollView.lastPinchTime = new Date().getTime();
                            pdfScrollView.pinchActive = false;
                            if (pdfScrollView.gpuZoomScale < 1.04) {
                                pdfScrollView.setGpuZoom(1.0);
                            }
                        }
                        onPinchCancelled: {
                            pdfScrollView.lastPinchTime = new Date().getTime();
                            pdfScrollView.pinchActive = false;
                            if (pdfScrollView.gpuZoomScale < 1.04) {
                                pdfScrollView.setGpuZoom(1.0);
                            }
                        }
                    }
                ]

                ScrollView {
                    id: pdfScrollView
                    visible: bookManager.isPdf && !bookManager.isPdfReflow
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Fill
                    scrollViewProperties.scrollMode: (pdfScrollView.gpuZoomScale > 1.01 || pdfScrollView.pinchActive) ? ScrollMode.None : ScrollMode.Vertical
                    scrollViewProperties.pinchToZoomEnabled: false
                    scrollViewProperties.minContentScale: 1.0
                    scrollViewProperties.maxContentScale: 1.0
                    focusPolicy: FocusPolicy.Touch
                    scrollRole: ScrollRole.Main

                property real pdfTouchStartX: 0
                property real pdfTouchStartY: 0
                property real pdfTouchStartTime: 0
                property real lastPdfTapTime: 0
                property real lastPdfTapX: 0
                property real lastPdfTapY: 0
                property bool suppressVisibleSync: false
                property real pageWidth: bookManager.screenWidth > 0 ? bookManager.screenWidth : 720
                property real pageGap: bookManager.dp(8)
                property real totalDocHeight: 1
                property int currentCenterPage: 1
                property int pendingJumpPage: 0
                property real jumpTargetY: -1
                property real lastPinchTime: 0
                property bool pinchActive: false
                property real gpuZoomScale: 1.0
                property real gpuTx: 0
                property real gpuTy: 0
                property real pinchStartScale: 1.0
                property real pinchStartTx: 0
                property real pinchStartTy: 0
                property real pinchStartMidX: 0
                property real pinchStartMidY: 0
                property bool gpuPanDragging: false
                property real gpuPanLastX: 0
                property real gpuPanLastY: 0
                property real kbdScrollTargetY: -1
                property real kbdScrollLastTime: 0
                property real kbdScrollLastSend: 0
                property int lastSyncedCenterPage: -1
                property real calibratedAspectRatio: 0
                property variant pageHeights: [0]
                property variant pageYOffsets: [0, 0]
                property variant pageSlots: []

                property bool selectModeActive: false
                property int selectPage: 1
                property int selectAnchorIdx: -1
                property int selectFocusIdx: -1
                property string selectedPdfText: ""
                property string pdfHighlightSearchQuery: ""
                property int lastPressedPage: 1
                property real lastPressedNormX: 0.5
                property real lastPressedNormY: 0.35
                property variant selBars: []
                property variant hlBars: []
                property string draggingHandle: ""
                property int dragFixedIdx: -1
                property bool bubbleSuppressedByDrag: false
                property bool bubbleSuppressedByScroll: false
                property bool touchDownInsideSel: false
                property real touchDownWinX: 0
                property real touchDownWinY: 0
                property real touchMaxDragDist: 0
                property real selStartDocX: 0
                property real selStartDocTopY: 0
                property real selStartDocBotY: 0
                property real selEndDocX: 0
                property real selEndDocTopY: 0
                property real selEndDocBotY: 0
                property real selDocLeft: 0
                property real selDocTop: 0
                property real selDocRight: 0
                property real selDocBottom: 0
                property real bubbleScreenX: 16
                property real bubbleScreenY: 120
                property real bubbleWidth: 320
                property real bubbleHeight: 48
                property real lastSelEdgeScrollTime: 0

                onVisibleChanged: {
                    if (visible && bookManager.isPdf && !bookManager.isPdfReflow) {
                        ensurePdfSlotsCreated();
                        if (bookManager.totalChapters > 0) {
                            if (pageHeights.length - 1 !== bookManager.totalChapters) {
                                jumpToPage(Math.max(1, bookManager.currentChapterIndex));
                            } else {
                                syncVisibleWindow();
                            }
                        }
                    }
                }

                function effectivePdfScale(va) {
                    if (va && va.width > 10 && pageWidth > 10) {
                        return Math.max(1.0, pageWidth / va.width);
                    }
                    return Math.max(1.0, pdfScrollView.contentScale);
                }

                function viewportSize() {
                    var va = pdfScrollView.viewableArea;
                    return {
                        w: (va.width > 10) ? va.width : pageWidth,
                        h: (va.height > 10) ? va.height : (bookManager.screenHeight > 0 ? bookManager.screenHeight : 720)
                    };
                }

                function setGpuZoom(targetScale, focusX, focusY) {
                    var s = Math.max(1.0, Math.min(5.0, targetScale));
                    if (s < 1.04) s = 1.0;
                    var vp = viewportSize();
                    var halfW = vp.w * 0.5;
                    var halfH = vp.h * 0.5;
                    var tx = 0;
                    var ty = 0;
                    if (s > 1.0) {
                        var fx = (focusX !== undefined) ? focusX : halfW;
                        var fy = (focusY !== undefined) ? focusY : halfH;
                        var r = s / Math.max(1.0, gpuZoomScale);
                        var maxTx = halfW * (s - 1.0);
                        var maxTy = halfH * (s - 1.0);
                        tx = Math.max(-maxTx, Math.min(maxTx, fx - halfW - (fx - halfW - gpuTx) * r));
                        ty = Math.max(-maxTy, Math.min(maxTy, fy - halfH - (fy - halfH - gpuTy) * r));
                    }
                    gpuZoomScale = s;
                    gpuTx = tx;
                    gpuTy = ty;
                    scaleX = s;
                    scaleY = s;
                    translationX = tx;
                    translationY = ty;
                }

                function panGpuBy(dx, dy) {
                    if (gpuZoomScale <= 1.01) return;
                    var vp = viewportSize();
                    var halfW = vp.w * 0.5;
                    var halfH = vp.h * 0.5;
                    var maxTx = halfW * (gpuZoomScale - 1.0);
                    var maxTy = halfH * (gpuZoomScale - 1.0);
                    gpuTx = Math.max(-maxTx, Math.min(maxTx, gpuTx + dx));
                    var wantTy = gpuTy + dy;
                    if (wantTy > maxTy) {
                        var overUp = wantTy - maxTy;
                        gpuTy = maxTy;
                        readerPage.scrollByDelta(-overUp / gpuZoomScale);
                    } else if (wantTy < -maxTy) {
                        var overDn = -maxTy - wantTy;
                        gpuTy = -maxTy;
                        readerPage.scrollByDelta(overDn / gpuZoomScale);
                    } else {
                        gpuTy = wantTy;
                    }
                    translationX = gpuTx;
                    translationY = gpuTy;
                }

                onContentScaleChanged: {
                    pdfTapTimer.stop();
                    lastPdfTapTime = 0;
                    lastPinchTime = new Date().getTime();
                }

                onViewableAreaChanged: {
                    if (!visible || pageSlots.length === 0) return;
                    if (pinchActive) return;
                    if (pendingJumpPage > 0 && pdfScrollView.viewableArea.height > 10) {
                        var jp = pendingJumpPage;
                        pendingJumpPage = 0;
                        jumpToPage(jp);
                        return;
                    }
                    if (suppressVisibleSync && jumpTargetY >= 0) {
                        var vaSync = pdfScrollView.viewableArea;
                        var docY = vaSync.y / effectivePdfScale(vaSync);
                        if (Math.abs(docY - jumpTargetY) > Math.max(80, vaSync.height * 0.5)) {
                            return;
                        }
                        jumpTargetY = -1;
                        suppressVisibleSync = false;
                    }
                    if (pageHeights.length > 1) {
                        syncVisibleWindow();
                    }
                    if (selectModeActive) {
                        bubbleSuppressedByScroll = true;
                        pdfScrollSettleTimer.restart();
                    }
                }

                function ensurePdfSlotsCreated() {
                    if (pageSlots.length === 0) {
                        var created = [];
                        for (var i = 0; i < 9; ++i) {
                            var sl = pdfPageSlotDef.createObject(pdfDocCanvas);
                            sl.hostScrollView = pdfScrollView;
                            pdfDocCanvas.add(sl);
                            created.push(sl);
                        }
                        pageSlots = created;
                    }
                }

                function ensurePdfHighlightBarsCreated() {
                    if (hlBars.length === 0) {
                        var hBars = [];
                        for (var h = 0; h < 20; ++h) {
                            var hb = pdfHighlightBarDef.createObject(pdfDocCanvas);
                            pdfDocCanvas.add(hb);
                            hBars.push(hb);
                        }
                        hlBars = hBars;
                        pdfDocCanvas.remove(pdfSelStartHandle);
                        pdfDocCanvas.add(pdfSelStartHandle);
                        pdfDocCanvas.remove(pdfSelEndHandle);
                        pdfDocCanvas.add(pdfSelEndHandle);
                    }
                }

                function ensurePdfSelBarsCreated() {
                    if (selBars.length === 0) {
                        var sBars = [];
                        for (var s = 0; s < 72; ++s) {
                            var sb = pdfHighlightBarDef.createObject(pdfDocCanvas);
                            pdfDocCanvas.add(sb);
                            sBars.push(sb);
                        }
                        selBars = sBars;
                        pdfDocCanvas.remove(pdfSelStartHandle);
                        pdfDocCanvas.add(pdfSelStartHandle);
                        pdfDocCanvas.remove(pdfSelEndHandle);
                        pdfDocCanvas.add(pdfSelEndHandle);
                    }
                }

                onCreationCompleted: {
                    console.log("[ReaderPage] pdfScrollView onCreationCompleted");
                    if (bookManager.isPdf && !bookManager.isPdfReflow) {
                        ensurePdfSlotsCreated();
                    }
                }

                attachedObjects: [
                    Timer {
                        id: pdfTapTimer
                        interval: 230
                        repeat: false
                        onTriggered: {
                            if ((new Date().getTime() - pdfScrollView.lastPinchTime) < 450) return;
                            if (!pdfScrollView.selectModeActive) {
                                readerPage.toggleFullscreen();
                            }
                        }
                    },
                    Timer {
                        id: pdfScrollSettleTimer
                        interval: 140
                        repeat: false
                        onTriggered: {
                            pdfScrollView.bubbleSuppressedByScroll = false;
                            if (pdfScrollView.selectModeActive) {
                                pdfScrollView.positionSelectionBubble();
                            }
                        }
                    },
                    Timer {
                        id: pdfJumpSyncGuardTimer
                        interval: 350
                        repeat: false
                        onTriggered: {
                            pdfScrollView.jumpTargetY = -1;
                            pdfScrollView.suppressVisibleSync = false;
                        }
                    },
                    Timer {
                        id: pdfKbdScrollFlushTimer
                        interval: 12
                        repeat: false
                        onTriggered: {
                            if (pdfScrollView.kbdScrollTargetY >= 0) {
                                pdfScrollView.kbdScrollLastSend = new Date().getTime();
                                pdfScrollView.scrollToPoint(0, pdfScrollView.kbdScrollTargetY, ScrollAnimation.None);
                            }
                        }
                    },
                    LayoutUpdateHandler {
                        id: pdfScrollLayoutHandler
                        onLayoutFrameChanged: {
                            if (pdfScrollView.pendingJumpPage > 0 && pdfScrollView.viewableArea.height > 10) {
                                var jp = pdfScrollView.pendingJumpPage;
                                pdfScrollView.pendingJumpPage = 0;
                                pdfScrollView.jumpToPage(jp);
                            }
                        }
                    },
                    ComponentDefinition {
                        id: pdfPageSlotDef
                        Container {
                            id: pageSlotRoot
                            property int boundPage: -1
                            property real pageWidth: 1440
                            property real pageHeight: 2044
                            property bool pageLoaded: false
                            property int boundWidth: 0
                            property variant hostScrollView

                            visible: boundPage > 0
                            preferredWidth: pageWidth
                            minWidth: pageWidth
                            preferredHeight: pageHeight
                            bottomPadding: bookManager.dp(8)
                            layout: DockLayout {}
                            background: bookManager.theme === "dark" ? Color.create("#111111") :
                                        (bookManager.theme === "sepia" ? Color.create("#EADFC4") : Color.create("#E0DDD6"))

                            layoutProperties: AbsoluteLayoutProperties {
                                id: slotAbsPos
                                positionX: 0
                                positionY: 0
                            }

                            onTouch: {
                                if (event.isDown() && pageSlotRoot.hostScrollView && pageSlotRoot.boundPage > 0) {
                                    pageSlotRoot.hostScrollView.noteSlotTouchDown(
                                        pageSlotRoot.boundPage,
                                        event.localX,
                                        event.localY,
                                        pageSlotRoot.pageWidth,
                                        pageSlotRoot.pageHeight
                                    );
                                }
                            }

                            function bindData(pg, yPos, w, h, loaded, imgVal, imgW) {
                                var rW = imgW ? imgW : 0;
                                var needImgUpdate = (boundPage !== pg || pageLoaded !== loaded || (loaded && rW > boundWidth));
                                boundPage = pg;
                                pageWidth = w;
                                pageHeight = h;
                                slotAbsPos.positionY = yPos;
                                pageLoaded = loaded;
                                boundWidth = loaded ? rW : 0;
                                if (needImgUpdate) {
                                    if (loaded && imgVal) {
                                        slotImgView.image = imgVal;
                                    } else {
                                        slotImgView.resetImage();
                                    }
                                }
                            }

                            function setPosY(yPos) {
                                if (Math.abs(slotAbsPos.positionY - yPos) >= 0.5) {
                                    slotAbsPos.positionY = yPos;
                                }
                            }

                            function clearSlot() {
                                boundPage = -1;
                                pageLoaded = false;
                                boundWidth = 0;
                                slotImgView.resetImage();
                            }

                            Container {
                                horizontalAlignment: HorizontalAlignment.Fill
                                verticalAlignment: VerticalAlignment.Fill
                                layout: DockLayout {}
                                background: bookManager.theme === "dark" ? Color.create("#1A1A1A") :
                                            (bookManager.theme === "sepia" ? Color.create("#F4ECD8") : Color.create("#FFFFFF"))

                                Label {
                                    visible: !pageSlotRoot.pageLoaded
                                    horizontalAlignment: HorizontalAlignment.Center
                                    verticalAlignment: VerticalAlignment.Center
                                    text: qsTr("Trang %1").arg(pageSlotRoot.boundPage > 0 ? pageSlotRoot.boundPage : 1) + Retranslate.onLanguageChanged
                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                    textStyle.color: Color.create(bookManager.uiMuted)
                                }

                                ImageView {
                                    id: slotImgView
                                    visible: pageSlotRoot.pageLoaded
                                    loadEffect: ImageViewLoadEffect.None
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    verticalAlignment: VerticalAlignment.Fill
                                    scalingMethod: ScalingMethod.AspectFit
                                }
                            }
                        }
                    },
                    ComponentDefinition {
                        id: pdfHighlightBarDef
                        Container {
                            visible: false
                            background: Color.create("#7000A8DF")
                            preferredWidth: 10
                            preferredHeight: 14
                            property string curHexColor: "#7000A8DF"
                            property real rx: 0
                            property real ry: 0
                            property real rw: 0
                            property real rh: 0
                            layoutProperties: AbsoluteLayoutProperties {
                                id: barAbsPos
                                positionX: 0
                                positionY: 0
                            }
                            function setRect(x, y, w, h, hexColor) {
                                var cw = Math.max(10, w);
                                var ch = Math.max(14, h);
                                barAbsPos.positionX = x;
                                barAbsPos.positionY = y;
                                preferredWidth = cw;
                                preferredHeight = ch;
                                rx = x; ry = y; rw = cw; rh = ch;
                                if (curHexColor !== hexColor) {
                                    curHexColor = hexColor;
                                    background = Color.create(hexColor);
                                }
                                visible = true;
                            }
                            function containsPoint(px, py, pad) {
                                return visible &&
                                    px >= (rx - pad) && px <= (rx + rw + pad) &&
                                    py >= (ry - pad) && py <= (ry + rh + pad);
                            }
                            function hideBar() {
                                visible = false;
                                rw = 0;
                                rh = 0;
                            }
                        }
                    }
                ]

                function fwd_openPdfOcrSheet(pg) {
                    var targetPg = (pg && pg >= 1) ? pg : bookManager.currentChapterIndex;
                    readerPage.getPdfOcrTextSheet().openForPage(targetPg);
                }

                function noteSlotTouchDown(pg, lx, ly, pw, ph) {
                    lastPressedPage = pg;
                    lastPressedNormX = Math.max(0.0, Math.min(1.0, lx / Math.max(1.0, pw)));
                    var imgH = Math.max(1.0, ph - pageGap);
                    lastPressedNormY = Math.max(0.0, Math.min(1.0, ly / imgH));
                }

                function findPageForDocY(docY) {
                    var totalCount = pageHeights.length - 1;
                    if (totalCount <= 0) return 1;
                    var lo = 1, hi = totalCount, cPg = 1;
                    while (lo <= hi) {
                        var mid = (lo + hi) >> 1;
                        var topY = pageYOffsets[mid];
                        var botY = topY + pageHeights[mid];
                        if (docY < topY) {
                            hi = mid - 1;
                        } else if (docY >= botY) {
                            lo = mid + 1;
                        } else {
                            return mid;
                        }
                    }
                    return (docY < pageYOffsets[1]) ? 1 : totalCount;
                }

                function mergeAndDrawBoxes(pg, words, ranges, bars, hexColor) {
                    if (!bars || bars.length === 0) return;
                    var totalCount = pageHeights.length - 1;
                    if (pg < 1 || pg > totalCount || !words || words.length === 0) {
                        for (var z = 0; z < bars.length; ++z) bars[z].hideBar();
                        return;
                    }
                    var pageTop = pageYOffsets[pg];
                    var imgH = Math.max(1.0, pageHeights[pg] - pageGap);
                    var bIdx = 0;

                    for (var r = 0; r < ranges.length && bIdx < bars.length; ++r) {
                        var lo = ranges[r].lo;
                        var hi = ranges[r].hi;
                        var col = ranges[r].color || hexColor;
                        var curLine = -999999;
                        var rx0 = 0, ry0 = 0, rx1 = 0, ry1 = 0;
                        var hasRun = false;

                        for (var i = lo; i <= hi; ++i) {
                            var w = words[i];
                            if (!hasRun || w.line !== curLine) {
                                if (hasRun && bIdx < bars.length) {
                                    bars[bIdx++].setRect(
                                        rx0 * pageWidth,
                                        pageTop + ry0 * imgH,
                                        (rx1 - rx0) * pageWidth,
                                        (ry1 - ry0) * imgH,
                                        col
                                    );
                                }
                                hasRun = true;
                                curLine = w.line;
                                rx0 = w.x0; ry0 = w.y0; rx1 = w.x1; ry1 = w.y1;
                            } else {
                                if (w.x0 < rx0) rx0 = w.x0;
                                if (w.y0 < ry0) ry0 = w.y0;
                                if (w.x1 > rx1) rx1 = w.x1;
                                if (w.y1 > ry1) ry1 = w.y1;
                            }
                        }
                        if (hasRun && bIdx < bars.length) {
                            bars[bIdx++].setRect(
                                rx0 * pageWidth,
                                pageTop + ry0 * imgH,
                                (rx1 - rx0) * pageWidth,
                                (ry1 - ry0) * imgH,
                                col
                            );
                        }
                    }
                    while (bIdx < bars.length) {
                        bars[bIdx++].hideBar();
                    }
                }

                function positionSelectionBubble() {
                    var va = pdfScrollView.viewableArea;
                    var s = effectivePdfScale(va);
                    var docX = va.x / s;
                    var docY = va.y / s;
                    var vp = viewportSize();
                    var viewW = vp.w;
                    var viewH = vp.h;
                    var halfW = viewW * 0.5;
                    var halfH = viewH * 0.5;
                    var g = Math.max(1.0, gpuZoomScale);
                    var scrLeft = halfW + ((selDocLeft - docX) - halfW) * g + gpuTx;
                    var scrRight = halfW + ((selDocRight - docX) - halfW) * g + gpuTx;
                    var scrTop = halfH + ((selDocTop - docY) - halfH) * g + gpuTy;
                    var scrBottom = halfH + ((selDocBottom - docY) - halfH) * g + gpuTy;
                    var bW = Math.max(200, bubbleWidth);
                    var bH = Math.max(36, bubbleHeight);
                    var margin = bookManager.dp(8);

                    var posX = (scrLeft + scrRight) * 0.5 - bW * 0.5;
                    posX = Math.max(margin, Math.min(viewW - bW - margin, posX));

                    var posY = scrTop - bH - bookManager.dp(10);
                    if (posY < margin) {
                        posY = scrBottom + bookManager.dp(10);
                        if (posY + bH > viewH - margin) {
                            posY = Math.max(margin, viewH - bH - margin);
                        }
                    }
                    bubbleScreenX = Math.round(posX);
                    bubbleScreenY = Math.round(posY);
                }

                function updateSelectionVisuals() {
                    if (!selectModeActive || selectAnchorIdx < 0 || selectFocusIdx < 0 ||
                        selectPage < 1 || selectPage >= pageHeights.length) {
                        for (var z = 0; z < selBars.length; ++z) selBars[z].hideBar();
                        selectedPdfText = "";
                        return;
                    }
                    ensurePdfSelBarsCreated();
                    var sel = bookManager.buildPdfSelection(selectPage, selectAnchorIdx, selectFocusIdx);
                    var barsData = sel ? sel.bars : null;
                    if (!barsData || barsData.length === 0) {
                        for (var z2 = 0; z2 < selBars.length; ++z2) selBars[z2].hideBar();
                        selectedPdfText = "";
                        return;
                    }

                    var pageTop = pageYOffsets[selectPage];
                    var imgH = Math.max(1.0, pageHeights[selectPage] - pageGap);
                    var bIdx = 0;
                    for (var b = 0; b < barsData.length && bIdx < selBars.length; ++b) {
                        var r = barsData[b];
                        selBars[bIdx++].setRect(
                            r.x0 * pageWidth,
                            pageTop + r.y0 * imgH,
                            (r.x1 - r.x0) * pageWidth,
                            (r.y1 - r.y0) * imgH,
                            "#7000A8DF"
                        );
                    }
                    while (bIdx < selBars.length) {
                        selBars[bIdx++].hideBar();
                    }

                    selectAnchorIdx = sel.lo;
                    selectFocusIdx = sel.hi;
                    selectedPdfText = sel.text ? sel.text : "";

                    selDocLeft = sel.minX * pageWidth;
                    selDocTop = pageTop + sel.minY * imgH;
                    selDocRight = sel.maxX * pageWidth;
                    selDocBottom = pageTop + sel.maxY * imgH;

                    selStartDocX = sel.loX0 * pageWidth;
                    selStartDocTopY = pageTop + sel.loY0 * imgH;
                    selStartDocBotY = pageTop + sel.loY1 * imgH;
                    selEndDocX = sel.hiX1 * pageWidth;
                    selEndDocTopY = pageTop + sel.hiY0 * imgH;
                    selEndDocBotY = pageTop + sel.hiY1 * imgH;

                    if (!bubbleSuppressedByDrag && !bubbleSuppressedByScroll) {
                        positionSelectionBubble();
                    }
                }

                function startDirectSelect(pg, normX, normY) {
                    var targetPg = (pg && pg >= 1) ? pg : Math.max(1, currentCenterPage);
                    var idx = bookManager.findNearestPdfWord(targetPg, normX, normY);
                    console.log("[ReaderPage] startDirectSelect pg=" + targetPg + " idx=" + idx);
                    if (idx < 0) {
                        readerPage.getPdfOcrTextSheet().openForPage(targetPg);
                        return false;
                    }
                    selectPage = targetPg;
                    selectModeActive = true;
                    draggingHandle = "";
                    dragFixedIdx = -1;
                    selectAnchorIdx = idx;
                    selectFocusIdx = idx;
                    updateSelectionVisuals();
                    return true;
                }

                function exitDirectSelect() {
                    selectModeActive = false;
                    draggingHandle = "";
                    dragFixedIdx = -1;
                    bubbleSuppressedByDrag = false;
                    bubbleSuppressedByScroll = false;
                    pdfScrollSettleTimer.stop();
                    touchDownInsideSel = false;
                    selectAnchorIdx = -1;
                    selectFocusIdx = -1;
                    selectedPdfText = "";
                    for (var z = 0; z < selBars.length; ++z) selBars[z].hideBar();
                }

                function handlePdfOcrCompleted(pg, success, txt) {
                    if (readerPage._pdfOcrTextSheet && readerPage._pdfOcrTextSheet.isOpen) return;
                    if (!selectModeActive || pg !== selectPage) return;
                    if (success) {
                        var idx = bookManager.findNearestPdfWord(pg, lastPressedNormX, lastPressedNormY);
                        if (idx >= 0) {
                            selectAnchorIdx = idx;
                            selectFocusIdx = idx;
                            updateSelectionVisuals();
                        }
                        readerToast.body = qsTr("Đã nhận diện xong OCR tiếng Việt") + Retranslate.onLanguageChanged;
                        readerToast.show();
                    } else {
                        readerToast.body = qsTr("Không nhận diện được văn bản trên trang này") + Retranslate.onLanguageChanged;
                        readerToast.show();
                    }
                }

                function handleDirectSelectTouch(event) {
                    if (!selectModeActive) return;
                    var va = pdfScrollView.viewableArea;
                    var s = Math.max(1.0, pdfScrollView.contentScale);
                    var docX = va.x / s + event.localX / s;
                    var docY = va.y / s + event.localY / s;

                    var pg = selectPage;
                    var totalCount = pageHeights.length - 1;
                    if (pg < 1 || pg > totalCount) return;

                    if (event.isDown()) {
                        touchDownWinX = event.windowX;
                        touchDownWinY = event.windowY;
                        touchMaxDragDist = 0;
                        draggingHandle = "";
                        dragFixedIdx = -1;
                        touchDownInsideSel = false;

                        var hitR = bookManager.dp(46) / s;
                        var hitR2 = hitR * hitR;
                        var knobOffX = bookManager.dp(6) / s;
                        var knobOffY = bookManager.dp(14) / s;

                        var sx = selStartDocX - knobOffX;
                        var sy = selStartDocBotY + knobOffY;
                        var ex = selEndDocX + knobOffX;
                        var ey = selEndDocBotY + knobOffY;

                        var dStart2 = (docX - sx) * (docX - sx) + (docY - sy) * (docY - sy);
                        var dEnd2 = (docX - ex) * (docX - ex) + (docY - ey) * (docY - ey);
                        var hitStartStem = (Math.abs(docX - selStartDocX) <= hitR * 0.55 &&
                                            docY >= selStartDocTopY - hitR * 0.35 &&
                                            docY <= sy + hitR);
                        var hitEndStem = (Math.abs(docX - selEndDocX) <= hitR * 0.55 &&
                                          docY >= selEndDocTopY - hitR * 0.35 &&
                                          docY <= ey + hitR);

                        var matchStart = (dStart2 <= hitR2) || hitStartStem;
                        var matchEnd = (dEnd2 <= hitR2) || hitEndStem;

                        if (matchStart && (!matchEnd || dStart2 <= dEnd2)) {
                            draggingHandle = "start";
                            dragFixedIdx = Math.max(selectAnchorIdx, selectFocusIdx);
                            bubbleSuppressedByDrag = true;
                        } else if (matchEnd) {
                            draggingHandle = "end";
                            dragFixedIdx = Math.min(selectAnchorIdx, selectFocusIdx);
                            bubbleSuppressedByDrag = true;
                        } else {
                            var pad = bookManager.dp(8) / s;
                            for (var z = 0; z < selBars.length; ++z) {
                                if (selBars[z].containsPoint(docX, docY, pad)) {
                                    touchDownInsideSel = true;
                                    break;
                                }
                            }
                        }
                        return;
                    }

                    if (event.isMove()) {
                        var dist = Math.abs(event.windowX - touchDownWinX) + Math.abs(event.windowY - touchDownWinY);
                        if (dist > touchMaxDragDist) touchMaxDragDist = dist;

                        if (draggingHandle !== "" && dragFixedIdx >= 0) {
                            var vhEdge = va.height > 100 ? va.height : 720;
                            var edgeMargin = bookManager.dp(46);
                            var nowEdge = new Date().getTime();
                            var curDocX = va.x / s;
                            var curDocY = va.y / s;
                            if ((nowEdge - lastSelEdgeScrollTime) > 550) {
                                if (event.localY <= edgeMargin) {
                                    lastSelEdgeScrollTime = nowEdge;
                                    if (curDocY > pageYOffsets[pg] + 10) {
                                        pdfScrollView.scrollToPoint(curDocX, Math.max(0, curDocY - Math.round(vhEdge * 0.35)), ScrollAnimation.None);
                                    }
                                    return;
                                } else if (event.localY >= vhEdge - edgeMargin) {
                                    lastSelEdgeScrollTime = nowEdge;
                                    if (curDocY + vhEdge < pageYOffsets[pg] + pageHeights[pg] - 10) {
                                        var maxDocY = Math.max(0, totalDocHeight - vhEdge);
                                        pdfScrollView.scrollToPoint(curDocX, Math.min(maxDocY, curDocY + Math.round(vhEdge * 0.35)), ScrollAnimation.None);
                                    }
                                    return;
                                }
                            }
                            var aimDocY = docY - bookManager.dp(16) / s;
                            var nx = Math.max(0.0, Math.min(1.0, docX / Math.max(1.0, pageWidth)));
                            var imgH = Math.max(1.0, pageHeights[pg] - pageGap);
                            var ny = Math.max(0.0, Math.min(1.0, (aimDocY - pageYOffsets[pg]) / imgH));
                            var idx = bookManager.findNearestPdfWord(pg, nx, ny);
                            if (idx >= 0) {
                                var newLo = Math.min(dragFixedIdx, idx);
                                var newHi = Math.max(dragFixedIdx, idx);
                                if (newLo !== selectAnchorIdx || newHi !== selectFocusIdx) {
                                    selectAnchorIdx = newLo;
                                    selectFocusIdx = newHi;
                                    updateSelectionVisuals();
                                }
                            }
                        }
                        return;
                    }

                    if (event.isUp() || event.isCancel()) {
                        var wasDragging = (draggingHandle !== "");
                        draggingHandle = "";
                        dragFixedIdx = -1;
                        bubbleSuppressedByDrag = false;
                        if (wasDragging && selectModeActive && !bubbleSuppressedByScroll) {
                            positionSelectionBubble();
                        }
                        if (!wasDragging && event.isUp() &&
                            touchMaxDragDist < bookManager.dp(14) &&
                            !touchDownInsideSel) {
                            exitDirectSelect();
                        }
                        touchDownInsideSel = false;
                    }
                }

                function findPhraseRangesInWords(words, phrase, hexColor, outRanges) {
                    if (!words || words.length === 0 || !phrase) return;
                    var tokens = phrase.trim().toLowerCase().split(/\s+/);
                    if (tokens.length === 0 || tokens[0] === "") return;

                    var tLen = tokens.length;
                    for (var i = 0; i <= words.length - tLen; ++i) {
                        var first = ("" + words[i].text).toLowerCase();
                        if (first.indexOf(tokens[0]) === -1) continue;
                        var ok = true;
                        for (var j = 1; j < tLen; ++j) {
                            var wt = ("" + words[i + j].text).toLowerCase();
                            if (wt.indexOf(tokens[j]) === -1) {
                                ok = false;
                                break;
                            }
                        }
                        if (ok) {
                            outRanges.push({ lo: i, hi: i + tLen - 1, color: hexColor });
                        }
                    }
                }

                function refreshPdfHighlights() {
                    if (!bookManager.isPdf || bookManager.isPdfReflow) return;
                    var pg = Math.max(1, currentCenterPage);
                    var hasQuery = (pdfHighlightSearchQuery && pdfHighlightSearchQuery.length > 0);
                    var hasPageHl = false;
                    var hls = bookManager.currentBookHighlights;
                    if (hls && hls.length > 0) {
                        for (var k = 0; k < hls.length; ++k) {
                            if (hls[k] && hls[k].chapterIndex === pg && hls[k].text) {
                                hasPageHl = true;
                                break;
                            }
                        }
                    }
                    if (!hasQuery && !hasPageHl) {
                        for (var z0 = 0; z0 < hlBars.length; ++z0) hlBars[z0].hideBar();
                        return;
                    }
                    ensurePdfHighlightBarsCreated();
                    console.log("[ReaderPage] refreshPdfHighlights pg=" + pg);
                    var words = bookManager.getPdfWordBoxes(pg);
                    if (!words || words.length === 0) {
                        for (var z = 0; z < hlBars.length; ++z) hlBars[z].hideBar();
                        return;
                    }
                    var ranges = [];
                    if (hasPageHl && hls && hls.length > 0) {
                        for (var i = 0; i < hls.length; ++i) {
                            var h = hls[i];
                            if (h && h.chapterIndex === pg && h.text) {
                                var hex = (h.color === "green") ? "#5522C55E" :
                                          (h.color === "blue") ? "#5538BDF8" :
                                          (h.color === "pink") ? "#55F472B6" :
                                          (h.color === "orange") ? "#55FB923C" :
                                          (h.color === "purple") ? "#55C084FC" :
                                          (h.color === "red") ? "#55F87171" : "#55EAB308";
                                findPhraseRangesInWords(words, h.text, hex, ranges);
                            }
                        }
                    }
                    if (hasQuery) {
                        findPhraseRangesInWords(words, pdfHighlightSearchQuery, "#77FF5722", ranges);
                    }
                    mergeAndDrawBoxes(pg, words, ranges, hlBars, "#55EAB308");
                }

                function fwd_startTtsOnPage(pg) {
                    if (pg && pg >= 1 && bookManager.currentChapterIndex !== pg) {
                        bookManager.goToChapter(pg);
                    }
                    bookManager.startTts();
                }

                function fwd_togglePdfReflowPage(pg) {
                    if (pg && pg >= 1 && bookManager.currentChapterIndex !== pg) {
                        bookManager.goToChapter(pg);
                    }
                    bookManager.togglePdfReflow();
                }

                function getPdfContentWidth() {
                    return pageWidth;
                }

                function getPdfContentHeight() {
                    return totalDocHeight;
                }

                function rebuildLayout() {
                    pdfKbdScrollFlushTimer.stop();
                    setGpuZoom(1.0);
                    kbdScrollTargetY = -1;
                    lastSyncedCenterPage = -1;
                    calibratedAspectRatio = 0;
                    var model = bookManager.pdfPagesModel;
                    var count = model ? model.size() : 0;
                    var w = (bookManager.screenWidth > 0) ? bookManager.screenWidth : 720;
                    var gap = bookManager.dp(8);
                    pageWidth = w;
                    pageGap = gap;

                    var heights = [0];
                    var offsets = [0, 0];
                    var y = 0;
                    for (var i = 0; i < count; ++i) {
                        var item = model.value(i);
                        var ar = (item && item.aspectRatio > 0) ? item.aspectRatio : 1.414;
                        var h = Math.round(w * ar) + gap;
                        heights.push(h);
                        offsets[i + 1] = y;
                        y += h;
                    }
                    offsets[count + 1] = Math.max(1, y);
                    pageHeights = heights;
                    pageYOffsets = offsets;
                    totalDocHeight = Math.max(1, y);

                    for (var s = 0; s < pageSlots.length; ++s) {
                        pageSlots[s].clearSlot();
                    }
                }

                function handleBookReloaded() {
                    if (bookManager.isPdf && !bookManager.isPdfReflow) {
                        jumpToPage(Math.max(1, bookManager.currentChapterIndex));
                    }
                }

                function handleModelItemUpdated(indexPath) {
                    if (!indexPath || indexPath.length === 0) return;
                    var pg = indexPath[0] + 1;
                    var count = pageHeights.length - 1;
                    if (pg < 1 || pg > count) {
                        rebuildLayout();
                        syncVisibleWindow();
                        return;
                    }
                    var item = bookManager.pdfPagesModel.value(pg - 1);
                    if (!item) return;
                    var ar = (item.aspectRatio > 0) ? item.aspectRatio : 1.414;
                    var newH = Math.round(pageWidth * ar) + pageGap;
                    var oldH = pageHeights[pg];
                    var deltaH = newH - oldH;
                    var didCalibrate = false;

                    if (item.isLoaded && item.aspectRatio > 0 && calibratedAspectRatio <= 0) {
                        calibratedAspectRatio = item.aspectRatio;
                        if (Math.abs(deltaH) >= 1) {
                            didCalibrate = true;
                            var anchorPg = Math.max(1, Math.min(count, currentCenterPage));
                            var vaCal = pdfScrollView.viewableArea;
                            var relY = vaCal.y - pageYOffsets[anchorPg];
                            var defH = Math.round(pageWidth * 1.414) + pageGap;
                            var hArrC = pageHeights.slice(0);
                            var oArrC = pageYOffsets.slice(0);
                            var curYC = 0;
                            for (var kC = 1; kC <= count; ++kC) {
                                if (kC === pg || Math.abs(hArrC[kC] - defH) < 1) {
                                    hArrC[kC] = newH;
                                }
                                oArrC[kC] = curYC;
                                curYC += hArrC[kC];
                            }
                            oArrC[count + 1] = Math.max(1, curYC);
                            pageHeights = hArrC;
                            pageYOffsets = oArrC;
                            totalDocHeight = Math.max(1, curYC);

                            for (var sC = 0; sC < pageSlots.length; ++sC) {
                                var slC = pageSlots[sC];
                                if (slC.boundPage >= 1 && slC.boundPage <= count) {
                                    slC.pageHeight = hArrC[slC.boundPage];
                                    slC.setPosY(oArrC[slC.boundPage]);
                                }
                            }
                            if (pendingJumpPage <= 0 && vaCal.height > 10) {
                                var anchoredY = Math.max(0, Math.min(Math.max(0, totalDocHeight - vaCal.height), oArrC[anchorPg] + relY));
                                kbdScrollTargetY = -1;
                                pdfScrollView.scrollToPoint(0, anchoredY, ScrollAnimation.None);
                            }
                        }
                    }

                    if (!didCalibrate && Math.abs(deltaH) >= 1) {
                        var va = pdfScrollView.viewableArea;
                        var sc = effectivePdfScale(va);
                        var docY = va.y / sc;
                        var wasAbove = (pageYOffsets[pg] + oldH) <= (docY + 10);
                        var hArr = pageHeights.slice(0);
                        var oArr = pageYOffsets.slice(0);
                        hArr[pg] = newH;
                        var curY = oArr[pg] + newH;
                        for (var k = pg + 1; k <= count; ++k) {
                            oArr[k] = curY;
                            curY += hArr[k];
                        }
                        oArr[count + 1] = Math.max(1, curY);
                        pageHeights = hArr;
                        pageYOffsets = oArr;
                        totalDocHeight = Math.max(1, curY);

                        for (var s = 0; s < pageSlots.length; ++s) {
                            var sl = pageSlots[s];
                            if (sl.boundPage > pg && sl.boundPage <= count) {
                                sl.setPosY(oArr[sl.boundPage]);
                            }
                        }
                        if (wasAbove && pendingJumpPage <= 0 && va.height > 10) {
                            pdfScrollView.scrollToPoint(0, Math.max(0, docY + deltaH), ScrollAnimation.None);
                            if (kbdScrollTargetY >= 0) kbdScrollTargetY = Math.max(0, kbdScrollTargetY + deltaH);
                        }
                    }

                    if (pageSlots.length > 0) {
                        var slot = pageSlots[(pg - 1) % pageSlots.length];
                        if (slot.boundPage === pg) {
                            var loaded = item.isLoaded ? true : false;
                            var rW = item.renderWidth ? item.renderWidth : 0;
                            console.log("[ReaderPage] itemUpdated pg=" + pg + " loaded=" + loaded + " w=" + rW);
                            slot.bindData(pg, pageYOffsets[pg], pageWidth, pageHeights[pg], loaded, loaded ? item.image : null, rW);
                        }
                    }
                }

                function syncVisibleWindow(overrideCenterY) {
                    if (pageSlots.length === 0) ensurePdfSlotsCreated();
                    var totalCount = pageHeights.length - 1;
                    if (totalCount <= 0 || pageSlots.length === 0) return;
                    var va = pdfScrollView.viewableArea;
                    var sc = effectivePdfScale(va);
                    var docY = va.y / sc;
                    var centerY = (overrideCenterY !== undefined)
                        ? Math.max(0, overrideCenterY)
                        : Math.max(0, docY + (va.height > 0 ? va.height * 0.5 : pageHeights[1] * 0.5));

                    var lo = 1;
                    var hi = totalCount;
                    var cPg = 1;
                    while (lo <= hi) {
                        var mid = (lo + hi) >> 1;
                        var topY = pageYOffsets[mid];
                        var botY = topY + pageHeights[mid];
                        if (centerY < topY) {
                            hi = mid - 1;
                        } else if (centerY >= botY) {
                            lo = mid + 1;
                        } else {
                            cPg = mid;
                            break;
                        }
                    }
                    if (lo > totalCount) cPg = totalCount;

                    if (cPg !== currentCenterPage) {
                        currentCenterPage = cPg;
                        if (!suppressVisibleSync) {
                            bookManager.setPdfVisiblePage(cPg);
                        }
                        refreshPdfHighlights();
                    }
                    if (overrideCenterY === undefined && cPg === lastSyncedCenterPage && cPg === currentCenterPage) {
                        return;
                    }
                    lastSyncedCenterPage = cPg;

                    var halfWin = Math.floor((pageSlots.length - 1) / 2);
                    var startPg = Math.max(1, cPg - halfWin);
                    var endPg = Math.min(totalCount, cPg + halfWin);

                    for (var i = 0; i < pageSlots.length; ++i) {
                        var sl = pageSlots[i];
                        if (sl.boundPage > 0 && (sl.boundPage < startPg || sl.boundPage > endPg)) {
                            sl.clearSlot();
                        }
                    }
                    for (var pg = startPg; pg <= endPg; ++pg) {
                        var slot = pageSlots[(pg - 1) % pageSlots.length];
                        var item = bookManager.pdfPagesModel.value(pg - 1);
                        var loaded = (item && item.isLoaded) ? true : false;
                        var rW = (item && item.renderWidth) ? item.renderWidth : 0;
                        var h = pageHeights[pg];
                        var yPos = pageYOffsets[pg];
                        if (slot.boundPage !== pg || slot.pageLoaded !== loaded || (loaded && rW > slot.boundWidth) || Math.abs(slot.pageHeight - h) >= 1) {
                            slot.bindData(pg, yPos, pageWidth, h, loaded, loaded ? item.image : null, rW);
                        } else {
                            slot.setPosY(yPos);
                        }
                    }

                    var prioOffsets = [0, 1, -1, 2, -2];
                    var targetFullW = bookManager.screenWidth > 0 ? bookManager.screenWidth : 720;
                    for (var p = 0; p < prioOffsets.length; ++p) {
                        var reqPg = cPg + prioOffsets[p];
                        if (reqPg >= startPg && reqPg <= endPg) {
                            var reqItem = bookManager.pdfPagesModel.value(reqPg - 1);
                            var reqW = (reqItem && reqItem.isLoaded && reqItem.renderWidth) ? reqItem.renderWidth : 0;
                            if (!reqItem || !reqItem.isLoaded || reqW < targetFullW) {
                                bookManager.requestPdfStreamPage(reqPg);
                            }
                        }
                    }
                }

                function jumpToPage(pageNum) {
                    ensurePdfSlotsCreated();
                    var modelSize = bookManager.pdfPagesModel ? bookManager.pdfPagesModel.size() : 0;
                    if (pageHeights.length - 1 !== modelSize) {
                        rebuildLayout();
                    }
                    var totalCount = pageHeights.length - 1;
                    if (totalCount <= 0) return;
                    var pg = Math.max(1, Math.min(totalCount, pageNum));

                    var va = pdfScrollView.viewableArea;
                    if (va.height <= 10) {
                        pendingJumpPage = pg;
                        return;
                    }
                    pendingJumpPage = 0;
                    var maxY = Math.max(0, totalDocHeight - va.height);
                    var targetY = Math.max(0, Math.min(maxY, pageYOffsets[pg]));
                    console.log("[ReaderPage] jumpToPage pg=" + pg + " targetY=" + targetY + " vaH=" + va.height);
                    pdfKbdScrollFlushTimer.stop();
                    kbdScrollTargetY = -1;
                    lastSyncedCenterPage = -1;
                    var sc = effectivePdfScale(va);
                    jumpTargetY = targetY;
                    suppressVisibleSync = true;
                    pdfJumpSyncGuardTimer.restart();
                    pdfScrollView.scrollToPoint(va.x / sc, targetY, ScrollAnimation.None);
                    currentCenterPage = pg;
                    bookManager.setPdfVisiblePage(pg);
                    syncVisibleWindow(targetY + va.height * 0.5);
                    refreshPdfHighlights();
                    readerPage.isRendering = false;
                    bookManager.stopWatchdog();
                }

                onTouch: {
                    if (event.isDown()) {
                        pdfTouchStartX = event.windowX;
                        pdfTouchStartY = event.windowY;
                        pdfTouchStartTime = new Date().getTime();
                    } else if (event.isUp()) {
                        if ((new Date().getTime() - lastPinchTime) < 450) return;
                        var dx = event.windowX - pdfTouchStartX;
                        var dy = event.windowY - pdfTouchStartY;
                        var dt = new Date().getTime() - pdfTouchStartTime;

                        if (Math.abs(dx) < 30 && Math.abs(dy) < 30 && dt < 450) {
                            var now = new Date().getTime();
                            if (now - lastPdfTapTime < 350) {
                                pdfTapTimer.stop();
                                lastPdfTapTime = 0;
                                if (pdfScrollView.gpuZoomScale > 1.05) {
                                    pdfScrollView.setGpuZoom(1.0);
                                } else {
                                    pdfScrollView.setGpuZoom(2.0, event.localX, event.localY);
                                }
                            } else {
                                lastPdfTapTime = now;
                                pdfScrollView.lastPdfTapX = event.localX;
                                pdfScrollView.lastPdfTapY = event.localY;
                                pdfTapTimer.start();
                            }
                        }
                    }
                }

                Container {
                    id: pdfDocCanvas
                    horizontalAlignment: HorizontalAlignment.Left
                    verticalAlignment: VerticalAlignment.Top
                    preferredWidth: pdfScrollView.pageWidth
                    minWidth: pdfScrollView.pageWidth
                    preferredHeight: pdfScrollView.totalDocHeight
                    minHeight: pdfScrollView.totalDocHeight
                    layout: AbsoluteLayout {}
                    background: bookManager.theme === "dark" ? Color.create("#111111") :
                                (bookManager.theme === "sepia" ? Color.create("#EADFC4") : Color.create("#E0DDD6"))

                    Container {
                        id: pdfSelStartHandle
                        visible: pdfScrollView.selectModeActive && pdfScrollView.selectedPdfText.length > 0
                        property real invS: 1.0 / Math.max(1.0, Math.min(3.5, pdfScrollView.contentScale))
                        property real knobSz: Math.round(bookManager.dp(24) * invS)
                        property real knobOffX: Math.round(bookManager.dp(6) * invS)
                        property real stemW: Math.max(2, Math.round(bookManager.dp(2) * invS))
                        property real lineH: Math.max(12, pdfScrollView.selStartDocBotY - pdfScrollView.selStartDocTopY)
                        preferredWidth: knobSz + knobOffX + stemW
                        preferredHeight: lineH + knobSz + 2
                        layout: AbsoluteLayout {}
                        layoutProperties: AbsoluteLayoutProperties {
                            positionX: pdfScrollView.selStartDocX - pdfSelStartHandle.knobSz * 0.5 - pdfSelStartHandle.knobOffX
                            positionY: pdfScrollView.selStartDocTopY
                        }
                        Container {
                            background: Color.create("#00A8DF")
                            preferredWidth: pdfSelStartHandle.stemW
                            preferredHeight: pdfSelStartHandle.lineH + 2
                            layoutProperties: AbsoluteLayoutProperties {
                                positionX: pdfSelStartHandle.knobSz * 0.5 + pdfSelStartHandle.knobOffX - pdfSelStartHandle.stemW * 0.5
                                positionY: 0
                            }
                        }
                        ImageView {
                            imageSource: "asset:///icons/ic_sel_handle.png"
                            preferredWidth: pdfSelStartHandle.knobSz
                            preferredHeight: pdfSelStartHandle.knobSz
                            scalingMethod: ScalingMethod.AspectFit
                            layoutProperties: AbsoluteLayoutProperties {
                                positionX: 0
                                positionY: pdfSelStartHandle.lineH
                            }
                        }
                    }

                    Container {
                        id: pdfSelEndHandle
                        visible: pdfScrollView.selectModeActive && pdfScrollView.selectedPdfText.length > 0
                        property real invS: 1.0 / Math.max(1.0, Math.min(3.5, pdfScrollView.contentScale))
                        property real knobSz: Math.round(bookManager.dp(24) * invS)
                        property real knobOffX: Math.round(bookManager.dp(6) * invS)
                        property real stemW: Math.max(2, Math.round(bookManager.dp(2) * invS))
                        property real lineH: Math.max(12, pdfScrollView.selEndDocBotY - pdfScrollView.selEndDocTopY)
                        preferredWidth: knobSz + knobOffX + stemW
                        preferredHeight: lineH + knobSz + 2
                        layout: AbsoluteLayout {}
                        layoutProperties: AbsoluteLayoutProperties {
                            positionX: pdfScrollView.selEndDocX - pdfSelEndHandle.knobSz * 0.5
                            positionY: pdfScrollView.selEndDocTopY
                        }
                        Container {
                            background: Color.create("#00A8DF")
                            preferredWidth: pdfSelEndHandle.stemW
                            preferredHeight: pdfSelEndHandle.lineH + 2
                            layoutProperties: AbsoluteLayoutProperties {
                                positionX: pdfSelEndHandle.knobSz * 0.5 - pdfSelEndHandle.stemW * 0.5
                                positionY: 0
                            }
                        }
                        ImageView {
                            imageSource: "asset:///icons/ic_sel_handle.png"
                            preferredWidth: pdfSelEndHandle.knobSz
                            preferredHeight: pdfSelEndHandle.knobSz
                            scalingMethod: ScalingMethod.AspectFit
                            layoutProperties: AbsoluteLayoutProperties {
                                positionX: pdfSelEndHandle.knobOffX
                                positionY: pdfSelEndHandle.lineH
                            }
                        }
                    }
                }
                }
            }

            // Transparent word-drag selection layer directly over original PDF page
            Container {
                id: pdfSelectTouchLayer
                visible: bookManager.isPdf && !bookManager.isPdfReflow && pdfScrollView.selectModeActive
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                onTouch: {
                    pdfScrollView.handleDirectSelectTouch(event);
                }
            }

            // Floating EPUB-style Selection Bubble directly above/below selected PDF text
            Container {
                id: pdfSelectionOverlay
                visible: bookManager.isPdf && !bookManager.isPdfReflow && pdfScrollView.selectModeActive && pdfScrollView.selectedPdfText.length > 0 && !pdfScrollView.bubbleSuppressedByDrag && !pdfScrollView.bubbleSuppressedByScroll
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                overlapTouchPolicy: OverlapTouchPolicy.Allow
                layout: AbsoluteLayout {}

                onVisibleChanged: {
                    if (visible) {
                        pdfBubbleFadeIn.play();
                        pdfBubbleScaleIn.play();
                    }
                }

                Container {
                    id: pdfSelectionBar
                    background: Color.create("#D4A359")
                    topPadding: 2
                    bottomPadding: 2
                    leftPadding: 2
                    rightPadding: 2
                    layout: DockLayout {}
                    layoutProperties: AbsoluteLayoutProperties {
                        positionX: pdfScrollView.bubbleScreenX
                        positionY: pdfScrollView.bubbleScreenY
                    }

                    animations: [
                        FadeTransition {
                            id: pdfBubbleFadeIn
                            fromOpacity: 0.0
                            toOpacity: 1.0
                            duration: 110
                            easingCurve: StockCurve.CubicOut
                        },
                        ScaleTransition {
                            id: pdfBubbleScaleIn
                            fromX: 0.94
                            toX: 1.0
                            fromY: 0.94
                            toY: 1.0
                            duration: 110
                            easingCurve: StockCurve.CubicOut
                        }
                    ]

                    attachedObjects: [
                        LayoutUpdateHandler {
                            onLayoutFrameChanged: {
                                if (layoutFrame.width > 10 && layoutFrame.height > 10) {
                                    pdfScrollView.bubbleWidth = layoutFrame.width;
                                    pdfScrollView.bubbleHeight = layoutFrame.height;
                                    pdfScrollView.positionSelectionBubble();
                                }
                            }
                        }
                    ]

                    Container {
                        background: Color.create("#121212")
                        preferredHeight: bookManager.dp(42)
                        layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                        // 1. Highlight
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        var txt = pdfScrollView.selectedPdfText;
                                        if (txt.length > 0) {
                                            var pg = pdfScrollView.selectPage;
                                            var newHlId = bookManager.addHighlight(txt, "", "yellow", pg, qsTr("Trang %1").arg(pg));
                                            pdfScrollView.exitDirectSelect();
                                            pdfScrollView.refreshPdfHighlights();
                                            readerPage.getHighlightNoteSheet().openForHighlight(newHlId, txt, "", "yellow");
                                        }
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_highlight.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 2. Speak (TTS)
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        var txt = pdfScrollView.selectedPdfText;
                                        if (txt.length > 0) {
                                            pdfScrollView.exitDirectSelect();
                                            ttsManager.startWithText(txt, "", false);
                                        }
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_tts.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 3. Copy
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        var txt = pdfScrollView.selectedPdfText;
                                        if (txt.length > 0) {
                                            bookManager.copyText(txt);
                                            pdfScrollView.exitDirectSelect();
                                            readerToast.body = qsTr("Đã sao chép vào bộ nhớ tạm") + Retranslate.onLanguageChanged;
                                            readerToast.show();
                                        }
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_copy.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 4. Dictionary
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        var txt = pdfScrollView.selectedPdfText;
                                        if (txt.length > 0) {
                                            pdfScrollView.exitDirectSelect();
                                            readerPage.getDictSheet().openWithWord(txt);
                                        }
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_book.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 5. Translate
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        var txt = pdfScrollView.selectedPdfText;
                                        if (txt.length > 0) {
                                            pdfScrollView.exitDirectSelect();
                                            readerPage.getDictSheet().openWithSentence(txt);
                                        }
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_translate.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 6. Search
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        var txt = pdfScrollView.selectedPdfText;
                                        if (txt.length > 0) {
                                            pdfScrollView.exitDirectSelect();
                                            readerPage.openSearchOverlay(txt);
                                        }
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_search.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 7. Re-run Offline Vietnamese OCR on this page image
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(10)
                            rightPadding: bookManager.dp(10)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp() && !bookManager.pdfOcrBusy) {
                                        readerToast.body = qsTr("Đang nhận diện OCR tiếng Việt...") + Retranslate.onLanguageChanged;
                                        readerToast.show();
                                        bookManager.runPdfOcrOnPage(pdfScrollView.selectPage, true);
                                    }
                                }
                            }
                            ImageView {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                preferredWidth: bookManager.dp(20)
                                preferredHeight: bookManager.dp(20)
                                imageSource: "asset:///icons/ic_ocr_scan.png"
                            }
                        }

                        Container { preferredWidth: 1; verticalAlignment: VerticalAlignment.Fill; background: Color.create("#2A251E") }

                        // 8. Close
                        Container {
                            preferredHeight: bookManager.dp(42)
                            leftPadding: bookManager.dp(11)
                            rightPadding: bookManager.dp(11)
                            layout: DockLayout {}
                            background: Color.Transparent
                            onTouch: {
                                if (event.isDown()) {
                                    background = Color.create("#A87932");
                                } else if (event.isUp() || event.isCancel()) {
                                    background = Color.Transparent;
                                    if (event.isUp()) {
                                        pdfScrollView.exitDirectSelect();
                                    }
                                }
                            }
                            Label {
                                horizontalAlignment: HorizontalAlignment.Center
                                verticalAlignment: VerticalAlignment.Center
                                text: "✕"
                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                textStyle.fontWeight: FontWeight.Bold
                                textStyle.color: Color.create("#E8ECF2")
                            }
                        }
                    }
                }
            }

            // Inline Top-Edge Search Overlay with Snippet + Chapter/Page Context
            Container {
                id: readerSearchOverlay
                visible: readerPage.searchOverlayOpen
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Top
                background: Color.create(bookManager.uiCard)
                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                property real rowHeightPx: bookManager.dp(82)

                // 1. Top Search Bar: Input + Match Count + Up/Down + Close
                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(6)
                    bottomPadding: bookManager.dp(6)
                    leftPadding: bookManager.dp(10)
                    rightPadding: bookManager.dp(8)
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    ImageView {
                        preferredWidth: bookManager.dp(20)
                        preferredHeight: bookManager.dp(20)
                        rightMargin: bookManager.dp(6)
                        verticalAlignment: VerticalAlignment.Center
                        scalingMethod: ScalingMethod.AspectFit
                        imageSource: bookManager.appTheme === "dark" ? "asset:///icons/ic_search.png" : "asset:///icons/ic_search_dark.png"
                    }

                    TextField {
                        id: overlaySearchField
                        verticalAlignment: VerticalAlignment.Center
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        hintText: qsTr("Nhập từ khóa tìm kiếm...") + Retranslate.onLanguageChanged
                        clearButtonVisible: true
                        input.submitKey: SubmitKey.Search
                        input.onSubmitted: {
                            overlaySearchDebounceTimer.stop();
                            var q = overlaySearchField.text.trim();
                            if (q === readerPage.activeOverlaySearchTerm && overlayResultsModel.size() > 0) {
                                readerPage.searchMoveSelection(+1);
                            } else {
                                readerPage.executeOverlaySearch();
                            }
                        }
                        onTextChanging: {
                            if (readerPage.searchOverlayOpen) {
                                overlaySearchDebounceTimer.restart();
                            }
                        }
                        eventHandlers: [
                            TrackpadHandler {
                                consumeTrackpadEvents: ConsumeTrackpadEvent.None
                                onTrackpad: {
                                    if (event.isMove() && Math.abs(event.deltaY) >= Math.abs(event.deltaX)) {
                                        readerPage.handleTrackpad(event);
                                    }
                                }
                            },
                            NavigationHandler {
                                consumeNavigationEvents: ConsumeNavigationEvent.None
                                onNavigation: {
                                    if (event.navigationEventType >= 2) {
                                        readerPage.handleNavigation(event);
                                    }
                                }
                            }
                        ]
                    }

                    Label {
                        visible: !bookManager.isSearching && overlayResultsModel.size() > 0
                        verticalAlignment: VerticalAlignment.Center
                        leftMargin: bookManager.dp(6)
                        rightMargin: bookManager.dp(4)
                        text: (readerPage.selectedSearchResultIdx >= 0 ? (readerPage.selectedSearchResultIdx + 1) : 1) + "/" + overlayResultsModel.size()
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.fontWeight: FontWeight.W500
                        textStyle.color: Color.create(bookManager.uiAccent)
                    }

                    Container {
                        preferredWidth: bookManager.dp(54)
                        minWidth: bookManager.dp(50)
                        preferredHeight: bookManager.dp(50)
                        minHeight: bookManager.dp(48)
                        leftMargin: bookManager.dp(4)
                        verticalAlignment: VerticalAlignment.Center
                        focusPolicy: FocusPolicy.Touch
                        layout: DockLayout {}
                        background: Color.create(bookManager.uiSurface)
                        onTouch: {
                            if (event.isUp()) {
                                readerPage.searchMoveSelection(-1);
                            }
                        }
                        Label {
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            text: "▲"
                            textStyle.base: SystemDefaults.TextStyles.BodyText
                            textStyle.fontWeight: FontWeight.Bold
                            textStyle.color: Color.create(bookManager.uiInk)
                        }
                    }

                    Container {
                        preferredWidth: bookManager.dp(54)
                        minWidth: bookManager.dp(50)
                        preferredHeight: bookManager.dp(50)
                        minHeight: bookManager.dp(48)
                        leftMargin: bookManager.dp(6)
                        verticalAlignment: VerticalAlignment.Center
                        focusPolicy: FocusPolicy.Touch
                        layout: DockLayout {}
                        background: Color.create(bookManager.uiSurface)
                        onTouch: {
                            if (event.isUp()) {
                                readerPage.searchMoveSelection(+1);
                            }
                        }
                        Label {
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            text: "▼"
                            textStyle.base: SystemDefaults.TextStyles.BodyText
                            textStyle.fontWeight: FontWeight.Bold
                            textStyle.color: Color.create(bookManager.uiInk)
                        }
                    }

                    Container {
                        preferredWidth: bookManager.dp(54)
                        minWidth: bookManager.dp(50)
                        preferredHeight: bookManager.dp(50)
                        minHeight: bookManager.dp(48)
                        leftMargin: bookManager.dp(6)
                        verticalAlignment: VerticalAlignment.Center
                        focusPolicy: FocusPolicy.Touch
                        layout: DockLayout {}
                        background: Color.create(bookManager.uiSurface)
                        onTouch: {
                            if (event.isUp()) {
                                readerPage.closeSearchOverlay();
                            }
                        }
                        Label {
                            horizontalAlignment: HorizontalAlignment.Center
                            verticalAlignment: VerticalAlignment.Center
                            text: "✕"
                            textStyle.base: SystemDefaults.TextStyles.BodyText
                            textStyle.fontWeight: FontWeight.Bold
                            textStyle.color: Color.create(bookManager.uiInk)
                        }
                    }
                }

                // 2. Searching Progress Indicator (full-book results shown directly below)
                Container {
                    visible: bookManager.isSearching
                    horizontalAlignment: HorizontalAlignment.Fill
                    leftPadding: bookManager.dp(10)
                    rightPadding: bookManager.dp(10)
                    bottomPadding: bookManager.dp(6)
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    ActivityIndicator {
                        visible: bookManager.isSearching
                        running: bookManager.isSearching
                        verticalAlignment: VerticalAlignment.Center
                        preferredWidth: bookManager.dp(20)
                        preferredHeight: bookManager.dp(20)
                        onVisibleChanged: { if (visible) start(); else stop(); }
                    }

                    Label {
                        leftMargin: bookManager.dp(6)
                        verticalAlignment: VerticalAlignment.Center
                        text: qsTr("Đang tìm kiếm trong sách...") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: Color.create(bookManager.uiMuted)
                    }
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    preferredHeight: 1
                    background: Color.create(bookManager.uiHairline)
                }

                // 3. Dropdown Results Box (context snippet before/after match + chapter & page)
                ListView {
                    id: overlayResultsList
                    visible: !bookManager.isSearching && overlayResultsModel.size() > 0
                    focusPolicy: FocusPolicy.Touch
                    horizontalAlignment: HorizontalAlignment.Fill
                    preferredHeight: Math.min(4, overlayResultsModel.size()) * readerSearchOverlay.rowHeightPx
                    maxHeight: 4 * readerSearchOverlay.rowHeightPx
                    snapMode: SnapMode.None

                    function itemType(data, indexPath) {
                        return "item";
                    }

                    dataModel: ArrayDataModel {
                        id: overlayResultsModel
                    }

                    listItemComponents: [
                        ListItemComponent {
                            type: "item"
                            CustomListItem {
                                dividerVisible: false
                                highlightAppearance: HighlightAppearance.Full

                                Container {
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    preferredHeight: bookManager.dp(82)
                                    background: ListItemData.isSelected
                                                ? (bookManager.appTheme === "dark" ? Color.create("#2C2418") : Color.create("#E6DAC3"))
                                                : Color.create(bookManager.uiBg)
                                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                                    Container {
                                        horizontalAlignment: HorizontalAlignment.Fill
                                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                        layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                        Container {
                                            preferredWidth: bookManager.dp(4)
                                            verticalAlignment: VerticalAlignment.Fill
                                            background: ListItemData.isSelected ? Color.create(bookManager.uiAccent) : Color.Transparent
                                        }

                                        Container {
                                            layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                            verticalAlignment: VerticalAlignment.Center
                                            leftPadding: bookManager.dp(10)
                                            rightPadding: bookManager.dp(12)
                                            topPadding: bookManager.dp(4)
                                            bottomPadding: bookManager.dp(4)
                                            layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                                            Container {
                                                horizontalAlignment: HorizontalAlignment.Fill
                                                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                                                Label {
                                                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                                    text: ListItemData.chapterTitle ? ListItemData.chapterTitle : ""
                                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                                    textStyle.fontWeight: FontWeight.W500
                                                    textStyle.color: ListItemData.isSelected ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiMuted)
                                                    autoSize.maxLineCount: 1
                                                }

                                                Label {
                                                    leftMargin: bookManager.dp(8)
                                                    text: (ListItemData.pageDisplay ? (ListItemData.pageDisplay + " • ") : "") + (ListItemData.rowDisplayNum ? ("#" + ListItemData.rowDisplayNum) : "")
                                                    textStyle.base: SystemDefaults.TextStyles.SmallText
                                                    textStyle.color: ListItemData.isSelected ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiMuted)
                                                }
                                            }

                                            Label {
                                                topMargin: bookManager.dp(2)
                                                text: ListItemData.snippet ? ListItemData.snippet : ""
                                                textFormat: TextFormat.Html
                                                textStyle.base: SystemDefaults.TextStyles.SmallText
                                                textStyle.color: ListItemData.isSelected ? Color.create(bookManager.uiInk) : Color.create(bookManager.uiMuted)
                                                multiline: true
                                                autoSize.maxLineCount: 2
                                            }
                                        }
                                    }

                                    Container {
                                        horizontalAlignment: HorizontalAlignment.Fill
                                        preferredHeight: 1
                                        background: Color.create(bookManager.uiHairline)
                                    }
                                }
                            }
                        }
                    ]

                    onTriggered: {
                        readerPage.selectOverlayResult(indexPath[0]);
                    }
                }

                // 4. Compact Empty State Banner
                Container {
                    visible: !bookManager.isSearching && overlayResultsModel.size() === 0 && readerPage.activeOverlaySearchTerm.length > 0
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(10)
                    bottomPadding: bookManager.dp(10)
                    leftPadding: bookManager.dp(12)
                    rightPadding: bookManager.dp(12)
                    background: Color.create(bookManager.uiBg)

                    Label {
                        horizontalAlignment: HorizontalAlignment.Center
                        text: qsTr("Không tìm thấy kết quả nào trong sách.") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: Color.create(bookManager.uiMuted)
                    }
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    preferredHeight: 2
                    background: Color.create(bookManager.uiAccent)
                }
            }

            // Page rendering loading overlay
            Container {
                id: readerRenderOverlay
                visible: readerPage.isRendering
                gestureHandlers: [
                    TapHandler {
                        onTapped: {
                            readerPage.handlePageRenderTimeout();
                        }
                    }
                ]
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: bookManager.theme === "dark" ? Color.create("#FF000000") :
                            (bookManager.theme === "sepia" ? Color.create("#FFF4ECD8") : Color.create("#FFFFFFFF"))
                layout: DockLayout {}

                Container {
                    horizontalAlignment: HorizontalAlignment.Center
                    verticalAlignment: VerticalAlignment.Center

                    ActivityIndicator {
                        horizontalAlignment: HorizontalAlignment.Center
                        visible: readerRenderOverlay.visible && readerPage._activated
                        running: readerRenderOverlay.visible && readerPage._activated
                        preferredWidth: 60
                        preferredHeight: 60
                        onCreationCompleted: { if (visible) start(); }
                        onVisibleChanged: { if (visible) start(); else stop(); }
                    }

                    Label {
                        topMargin: 14
                        horizontalAlignment: HorizontalAlignment.Center
                        text: qsTr("Đang hiển thị nội dung...") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: bookManager.theme === "dark" ? Color.create("#AAAAAA") :
                                         (bookManager.theme === "sepia" ? Color.create("#665544") : Color.create("#5C554C"))
                    }

                    Label {
                        topMargin: 8
                        horizontalAlignment: HorizontalAlignment.Center
                        text: qsTr("Chạm màn hình để hủy") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: bookManager.theme === "dark" ? Color.White :
                                         (bookManager.theme === "sepia" ? Color.create("#3E2D1D") : Color.Black)
                    }
                }
            }

            // Chrome dismissal on tap is handled directly inside WebView JS (window.isChromeVisible)
            // and pdfScrollView.onTouch so that scroll, text selection, highlights, footnotes, and
            // double-tap zoom remain interactive even while chrome is open.
            Container {
                id: chromeDismissOverlay
                visible: false
                enabled: false
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
            }

            // =========================================================================
            // NON-BLOCKING WARM AMBER NIGHT FILTER OVERLAY
            // =========================================================================
            Container {
                id: warmNightOverlay
                visible: bookManager.warmFilterEnabled
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                touchPropagationMode: TouchPropagationMode.None
                overlapTouchPolicy: OverlapTouchPolicy.Allow
                background: Color.create(0.96, 0.54, 0.08, Math.max(0.06, Math.min(0.42, bookManager.warmFilterIntensity / 145.0)))
            }

            // =========================================================================
            // NON-BLOCKING PER-FORMAT SCREEN BRIGHTNESS OVERLAY
            // =========================================================================
            Container {
                id: brightnessDimOverlay
                visible: bookManager.readerBrightness < 100
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                touchPropagationMode: TouchPropagationMode.None
                overlapTouchPolicy: OverlapTouchPolicy.Allow
                background: Color.create(0.0, 0.0, 0.0, Math.max(0.0, Math.min(0.80, (100 - bookManager.readerBrightness) / 100.0)))
            }

            // =========================================================================
            // FOOTNOTE POPUP OVERLAY
            // Displays footnote / annotation content in a floating modal card
            // =========================================================================
            Container {
                id: footnoteOverlayContainer
                visible: false
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: Color.create(0.0, 0.0, 0.0, 0.6)
                touchPropagationMode: TouchPropagationMode.Full

                property string footnoteTitle: qsTr("Chú thích")
                property string footnoteBody: ""

                layout: DockLayout {}

                gestureHandlers: [
                    TapHandler {
                        onTapped: {
                            footnoteOverlayContainer.visible = false;
                        }
                    }
                ]

                Container {
                    horizontalAlignment: HorizontalAlignment.Center
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: bookManager.screenWidth > 0 ? Math.min(bookManager.screenWidth - bookManager.dp(48), bookManager.dp(500)) : bookManager.dp(460)
                    gestureHandlers: [
                        TapHandler {
                            onTapped: {}
                        }
                    ]
                    maxHeight: bookManager.dp(440)
                    background: bookManager.theme === "dark" ? Color.create("#121212") :
                                (bookManager.theme === "sepia" ? Color.create("#F4ECD8") : Color.create("#FFFFFF"))
                    topPadding: bookManager.dp(16)
                    bottomPadding: bookManager.dp(16)
                    leftPadding: bookManager.dp(20)
                    rightPadding: bookManager.dp(20)
                    touchPropagationMode: TouchPropagationMode.Full

                    layout: StackLayout {
                        orientation: LayoutOrientation.TopToBottom
                    }

                    // Header: Title & Close Button
                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        layout: StackLayout {
                            orientation: LayoutOrientation.LeftToRight
                        }

                        Label {
                            layoutProperties: StackLayoutProperties {
                                spaceQuota: 1.0
                            }
                            verticalAlignment: VerticalAlignment.Center
                            text: footnoteOverlayContainer.footnoteTitle
                            textStyle.base: SystemDefaults.TextStyles.TitleText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.color: bookManager.theme === "dark" ? Color.create("#F5EFE6") :
                                             (bookManager.theme === "sepia" ? Color.create("#3E2D1D") : Color.create("#1C1916"))
                            autoSize.maxLineCount: 1
                        }

                        ImageButton {
                            accessibility.name: qsTr("Đóng") + Retranslate.onLanguageChanged
                            verticalAlignment: VerticalAlignment.Center
                            defaultImageSource: bookManager.theme === "dark" ? "asset:///icons/ic_clear.png" :
                                                (bookManager.theme === "sepia" ? "asset:///icons/ic_clear_sepia.png" : "asset:///icons/ic_clear_dark.png")
                            pressedImageSource: bookManager.theme === "dark" ? "asset:///icons/ic_clear.png" :
                                                (bookManager.theme === "sepia" ? "asset:///icons/ic_clear_sepia.png" : "asset:///icons/ic_clear_dark.png")
                            preferredWidth: bookManager.dp(48)
                            preferredHeight: bookManager.dp(48)
                            onClicked: {
                                footnoteOverlayContainer.visible = false;
                            }
                        }
                    }

                    Divider {
                        topMargin: bookManager.dp(8)
                        bottomMargin: bookManager.dp(10)
                    }

                    // Content ScrollView
                    ScrollView {
                        horizontalAlignment: HorizontalAlignment.Fill
                        maxHeight: bookManager.dp(340)
                        scrollRole: ScrollRole.None

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            topPadding: bookManager.dp(4)
                            bottomPadding: bookManager.dp(8)

                            Label {
                                horizontalAlignment: HorizontalAlignment.Fill
                                text: footnoteOverlayContainer.footnoteBody
                                multiline: true
                                textStyle.base: SystemDefaults.TextStyles.BodyText
                                textStyle.color: bookManager.theme === "dark" ? Color.create("#E6DFD3") :
                                                 (bookManager.theme === "sepia" ? Color.create("#3E2D1D") : Color.create("#2B2621"))
                            }
                        }
                    }
                }
            }

            // READING RULER OVERLAY (non-intercepting horizontal highlight band)
            Container {
                id: readingRulerOverlay
                visible: readerPage.readingRulerEnabled && !readerPage.isRendering && (!bookManager.isPdf || bookManager.isPdfReflow)
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Center
                preferredHeight: bookManager.dp(56)
                background: Color.create(0.85, 0.67, 0.38, 0.14)
                touchPropagationMode: TouchPropagationMode.PassThrough
                overlapTouchPolicy: OverlapTouchPolicy.Allow
            }

            // KEYBOARD SHORTCUTS HELP OVERLAY (O)
            Container {
                id: shortcutsOverlay
                visible: readerPage.showShortcutsHelp
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: Color.create(0.0, 0.0, 0.0, 0.65)
                layout: DockLayout {}
                gestureHandlers: [
                    TapHandler { onTapped: { readerPage.showShortcutsHelp = false; } }
                ]

                Container {
                    horizontalAlignment: HorizontalAlignment.Center
                    verticalAlignment: VerticalAlignment.Center
                    preferredWidth: bookManager.dp(560)
                    maxWidth: bookManager.dp(620)
                    background: Color.create(bookManager.uiCard)
                    topPadding: bookManager.dp(16)
                    bottomPadding: bookManager.dp(16)
                    leftPadding: bookManager.dp(18)
                    rightPadding: bookManager.dp(18)
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                    gestureHandlers: [ TapHandler { onTapped: {} } ]

                    Label {
                        text: qsTr("Phím tắt bàn phím BB10") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.TitleText
                        textStyle.fontWeight: FontWeight.Bold
                        textStyle.color: Color.create(bookManager.uiAccent)
                    }
                    Label {
                        topMargin: bookManager.dp(10)
                        multiline: true
                        text: qsTr("Space / Backspace: Trang sau / trước (hoặc TTS)\nN / P: Chương sau / trước · T / B: Đầu / Cuối\nU: Quay lại vị trí trước · Enter: Toàn màn hình\nZ / X: Tăng / giảm cỡ chữ · D: Đổi màu nền\nG / F / M / H: Mục lục / Tìm / Đánh dấu / Ghi chú\nL / A: Từ điển / Đọc TTS · O: Bảng này") + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: Color.create(bookManager.uiInk)
                    }
                    Button {
                        topMargin: bookManager.dp(14)
                        horizontalAlignment: HorizontalAlignment.Right
                        text: qsTr("Đóng") + Retranslate.onLanguageChanged
                        onClicked: { readerPage.showShortcutsHelp = false; }
                    }
                }
            }

            // READING LAYOUT POPUP (mode / columns / line spacing)
            Container {
                id: layoutPickerOverlay
                visible: readerPage.showLayoutPopup && readerPage.showDisplayHud && !readerPage.fullscreenMode && !ttsManager.active
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: Color.create(0.0, 0.0, 0.0, 0.35)
                touchPropagationMode: TouchPropagationMode.Full
                layout: DockLayout {}
                gestureHandlers: [ TapHandler { onTapped: { readerPage.showLayoutPopup = false; } } ]

                property bool isSyncingHud: false
                property string syncedReadingMode: bookManager.readingMode
                property string syncedColumnLayout: bookManager.columnLayout
                property string syncedLineSpacing: bookManager.lineSpacing

                function syncHudLayoutControls() {
                    if (!hudReadingModeControl || !hudColumnControl || !hudSpacingControl) {
                        return;
                    }
                    isSyncingHud = true;
                    hudReadingModeControl.selectedIndex = (bookManager.readingMode === "scroll" ? 1 : 0);
                    hudColumnControl.selectedIndex = (bookManager.columnLayout === "double" ? 1 : 0);
                    hudSpacingControl.selectedIndex = (bookManager.lineSpacing === "tight" ? 0 : (bookManager.lineSpacing === "loose" ? 2 : 1));
                    isSyncingHud = false;
                }

                onCreationCompleted: {
                    syncHudLayoutControls();
                }

                onVisibleChanged: {
                    if (visible) {
                        syncHudLayoutControls();
                    }
                }

                onSyncedReadingModeChanged: {
                    syncHudLayoutControls();
                }

                onSyncedColumnLayoutChanged: {
                    syncHudLayoutControls();
                }

                onSyncedLineSpacingChanged: {
                    syncHudLayoutControls();
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Bottom
                    leftMargin: bookManager.dp(12)
                    rightMargin: bookManager.dp(12)
                    bottomMargin: bookManager.dp(14)
                    background: Color.create(bookManager.uiCard)
                    touchPropagationMode: TouchPropagationMode.Full
                    gestureHandlers: [ TapHandler { onTapped: {} } ]
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        preferredHeight: bookManager.dp(3)
                        background: Color.create(bookManager.uiAccent)
                    }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        topPadding: bookManager.dp(14)
                        bottomPadding: bookManager.dp(14)
                        leftPadding: bookManager.dp(14)
                        rightPadding: bookManager.dp(14)
                        layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                        Label {
                            bottomMargin: bookManager.dp(6)
                            text: qsTr("CHUYỂN TRANG") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SmallText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.color: Color.create(bookManager.uiMuted)
                        }
                        SegmentedControl {
                            id: hudReadingModeControl
                            horizontalAlignment: HorizontalAlignment.Fill
                            bottomMargin: bookManager.dp(14)
                            onSelectedValueChanged: {
                                if (!layoutPickerOverlay.isSyncingHud && selectedValue && selectedValue !== bookManager.readingMode) { bookManager.setReadingMode(selectedValue); }
                            }
                            Option { text: qsTr("Lật trang") + Retranslate.onLanguageChanged; value: "paged"; selected: bookManager.readingMode === "paged" }
                            Option { text: qsTr("Liên tục") + Retranslate.onLanguageChanged; value: "scroll"; selected: bookManager.readingMode === "scroll" }
                        }
                        Label {
                            bottomMargin: bookManager.dp(6)
                            text: qsTr("BỐ CỤC CỘT") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SmallText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.color: Color.create(bookManager.uiMuted)
                        }
                        SegmentedControl {
                            id: hudColumnControl
                            horizontalAlignment: HorizontalAlignment.Fill
                            bottomMargin: bookManager.dp(14)
                            onSelectedValueChanged: {
                                if (!layoutPickerOverlay.isSyncingHud && selectedValue && selectedValue !== bookManager.columnLayout) { bookManager.setColumnLayout(selectedValue); }
                            }
                            Option { text: qsTr("1 cột") + Retranslate.onLanguageChanged; value: "single"; selected: bookManager.columnLayout !== "double" }
                            Option { text: qsTr("2 cột") + Retranslate.onLanguageChanged; value: "double"; selected: bookManager.columnLayout === "double" }
                        }
                        Label {
                            bottomMargin: bookManager.dp(6)
                            text: qsTr("DÃN DÒNG") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SmallText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.color: Color.create(bookManager.uiMuted)
                        }
                        SegmentedControl {
                            id: hudSpacingControl
                            horizontalAlignment: HorizontalAlignment.Fill
                            bottomMargin: 0
                            onSelectedValueChanged: {
                                if (!layoutPickerOverlay.isSyncingHud && selectedValue && selectedValue !== bookManager.lineSpacing) { bookManager.setLineSpacing(selectedValue); }
                            }
                            Option { text: qsTr("Hẹp") + Retranslate.onLanguageChanged; value: "tight"; selected: bookManager.lineSpacing === "tight" }
                            Option { text: qsTr("Vừa") + Retranslate.onLanguageChanged; value: "normal"; selected: bookManager.lineSpacing === "normal" }
                            Option { text: qsTr("Rộng") + Retranslate.onLanguageChanged; value: "loose"; selected: bookManager.lineSpacing === "loose" }
                        }
                    }
                }
            }

            // FONT SIZE POPUP (A- / size / A+)
            Container {
                id: fontPickerOverlay
                visible: readerPage.showFontPopup && readerPage.showDisplayHud && !readerPage.fullscreenMode && !ttsManager.active
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: Color.create(0.0, 0.0, 0.0, 0.35)
                touchPropagationMode: TouchPropagationMode.Full
                layout: DockLayout {}
                gestureHandlers: [ TapHandler { onTapped: { readerPage.showFontPopup = false; } } ]

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Bottom
                    leftMargin: bookManager.dp(12)
                    rightMargin: bookManager.dp(12)
                    bottomMargin: bookManager.dp(14)
                    background: Color.create(bookManager.uiCard)
                    touchPropagationMode: TouchPropagationMode.Full
                    gestureHandlers: [ TapHandler { onTapped: {} } ]
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        preferredHeight: bookManager.dp(3)
                        background: Color.create(bookManager.uiAccent)
                    }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        topPadding: bookManager.dp(14)
                        bottomPadding: bookManager.dp(14)
                        leftPadding: bookManager.dp(14)
                        rightPadding: bookManager.dp(14)
                        layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                        DropDown {
                            id: hudFontDropDown
                            property bool isSyncing: false
                            horizontalAlignment: HorizontalAlignment.Fill
                            bottomMargin: bookManager.dp(14)
                            title: qsTr("Phông chữ") + Retranslate.onLanguageChanged
                            onSelectedValueChanged: {
                                if (!isSyncing && selectedValue && selectedValue !== bookManager.fontFamily) {
                                    bookManager.setFontFamily(selectedValue);
                                    readerPage.applyStyleLive();
                                }
                            }
                        }

                        Label {
                            bottomMargin: bookManager.dp(10)
                            text: qsTr("CỠ CHỮ") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SmallText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.color: Color.create(bookManager.uiMuted)
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            Button {
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                preferredHeight: bookManager.dp(46)
                                enabled: bookManager.fontSize > 10
                                imageSource: bookManager.appTheme === "dark" ?
                                             "asset:///icons/ic_font_dec.png" : "asset:///icons/ic_font_dec_dark.png"
                                onClicked: { readerPage.decreaseFont(); }
                            }
                            Label {
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                verticalAlignment: VerticalAlignment.Center
                                horizontalAlignment: HorizontalAlignment.Center
                                textStyle.textAlign: TextAlign.Center
                                textStyle.fontWeight: FontWeight.W500
                                textStyle.color: Color.create(bookManager.uiInk)
                                text: bookManager.fontSize + " px"
                            }
                            Button {
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                preferredHeight: bookManager.dp(46)
                                enabled: bookManager.fontSize < 36
                                imageSource: bookManager.appTheme === "dark" ?
                                             "asset:///icons/ic_font_inc.png" : "asset:///icons/ic_font_inc_dark.png"
                                onClicked: { readerPage.increaseFont(); }
                            }
                        }
                    }
                }
            }

            // =========================================================================
            // 3-MODE READING THEME POPUP (Opened from Quick HUD Theme Button)
            // =========================================================================
            Container {
                id: themePickerOverlay
                visible: readerPage.showThemePopup && readerPage.showDisplayHud && !readerPage.fullscreenMode && !ttsManager.active
                horizontalAlignment: HorizontalAlignment.Fill
                verticalAlignment: VerticalAlignment.Fill
                background: Color.create(0.0, 0.0, 0.0, 0.35)
                touchPropagationMode: TouchPropagationMode.Full
                layout: DockLayout {}

                gestureHandlers: [
                    TapHandler {
                        onTapped: {
                            readerPage.showThemePopup = false;
                        }
                    }
                ]

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    verticalAlignment: VerticalAlignment.Bottom
                    leftMargin: bookManager.dp(12)
                    rightMargin: bookManager.dp(12)
                    bottomMargin: bookManager.dp(14)
                    background: Color.create(bookManager.uiCard)
                    touchPropagationMode: TouchPropagationMode.Full
                    gestureHandlers: [ TapHandler { onTapped: {} } ]
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        preferredHeight: bookManager.dp(3)
                        background: Color.create(bookManager.uiAccent)
                    }

                    Container {
                        horizontalAlignment: HorizontalAlignment.Fill
                        topPadding: bookManager.dp(14)
                        bottomPadding: bookManager.dp(14)
                        leftPadding: bookManager.dp(14)
                        rightPadding: bookManager.dp(14)
                        layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                        Label {
                            bottomMargin: bookManager.dp(10)
                            text: qsTr("MÀU NỀN ĐỌC") + Retranslate.onLanguageChanged
                            textStyle.base: SystemDefaults.TextStyles.SmallText
                            textStyle.fontWeight: FontWeight.W500
                            textStyle.color: Color.create(bookManager.uiMuted)
                        }

                        Container {
                            horizontalAlignment: HorizontalAlignment.Fill
                            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                            // Option 1: Dark (AMOLED)
                            Container {
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                background: bookManager.theme === "dark" ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiHairline)
                                topPadding: bookManager.dp(2)
                                bottomPadding: bookManager.dp(2)
                                leftPadding: bookManager.dp(2)
                                rightPadding: bookManager.dp(2)
                                gestureHandlers: [
                                    TapHandler {
                                        onTapped: {
                                            bookManager.setTheme("dark");
                                            readerPage.showThemePopup = false;
                                        }
                                    }
                                ]
                                Container {
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    background: Color.create("#000000")
                                    topPadding: bookManager.dp(12)
                                    bottomPadding: bookManager.dp(12)
                                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                                    ImageView {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        preferredWidth: bookManager.dp(36)
                                        preferredHeight: bookManager.dp(36)
                                        scalingMethod: ScalingMethod.AspectFit
                                        imageSource: "asset:///icons/ic_mode_dark.png"
                                    }
                                    Label {
                                        topMargin: bookManager.dp(6)
                                        horizontalAlignment: HorizontalAlignment.Center
                                        text: qsTr("Tối") + Retranslate.onLanguageChanged
                                        textStyle.base: SystemDefaults.TextStyles.SmallText
                                        textStyle.fontWeight: FontWeight.W500
                                        textStyle.color: bookManager.theme === "dark" ? Color.create("#D9AB60") : Color.create("#F5EFE6")
                                    }
                                }
                            }

                            // Option 2: Sepia
                            Container {
                                leftMargin: bookManager.dp(8)
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                background: bookManager.theme === "sepia" ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiHairline)
                                topPadding: bookManager.dp(2)
                                bottomPadding: bookManager.dp(2)
                                leftPadding: bookManager.dp(2)
                                rightPadding: bookManager.dp(2)
                                gestureHandlers: [
                                    TapHandler {
                                        onTapped: {
                                            bookManager.setTheme("sepia");
                                            readerPage.showThemePopup = false;
                                        }
                                    }
                                ]
                                Container {
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    background: Color.create("#F4ECD8")
                                    topPadding: bookManager.dp(12)
                                    bottomPadding: bookManager.dp(12)
                                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                                    ImageView {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        preferredWidth: bookManager.dp(36)
                                        preferredHeight: bookManager.dp(36)
                                        scalingMethod: ScalingMethod.AspectFit
                                        imageSource: "asset:///icons/ic_mode_sepia_dark.png"
                                    }
                                    Label {
                                        topMargin: bookManager.dp(6)
                                        horizontalAlignment: HorizontalAlignment.Center
                                        text: qsTr("Sepia") + Retranslate.onLanguageChanged
                                        textStyle.base: SystemDefaults.TextStyles.SmallText
                                        textStyle.fontWeight: FontWeight.W500
                                        textStyle.color: Color.create("#3E2D1D")
                                    }
                                }
                            }

                            // Option 3: Light
                            Container {
                                leftMargin: bookManager.dp(8)
                                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                                background: bookManager.theme === "light" ? Color.create(bookManager.uiAccent) : Color.create(bookManager.uiHairline)
                                topPadding: bookManager.dp(2)
                                bottomPadding: bookManager.dp(2)
                                leftPadding: bookManager.dp(2)
                                rightPadding: bookManager.dp(2)
                                gestureHandlers: [
                                    TapHandler {
                                        onTapped: {
                                            bookManager.setTheme("light");
                                            readerPage.showThemePopup = false;
                                        }
                                    }
                                ]
                                Container {
                                    horizontalAlignment: HorizontalAlignment.Fill
                                    background: Color.create("#FFFFFF")
                                    topPadding: bookManager.dp(12)
                                    bottomPadding: bookManager.dp(12)
                                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }
                                    ImageView {
                                        horizontalAlignment: HorizontalAlignment.Center
                                        preferredWidth: bookManager.dp(36)
                                        preferredHeight: bookManager.dp(36)
                                        scalingMethod: ScalingMethod.AspectFit
                                        imageSource: "asset:///icons/ic_mode_light_dark.png"
                                    }
                                    Label {
                                        topMargin: bookManager.dp(6)
                                        horizontalAlignment: HorizontalAlignment.Center
                                        text: qsTr("Sáng") + Retranslate.onLanguageChanged
                                        textStyle.base: SystemDefaults.TextStyles.SmallText
                                        textStyle.fontWeight: FontWeight.W500
                                        textStyle.color: Color.create("#1C1916")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- TTS Voice Reader Floating Controller Panel ---
        Container {
            id: ttsControlPanel
            visible: ttsManager.active
            horizontalAlignment: HorizontalAlignment.Fill
            background: Color.create(bookManager.uiAccent)
            topPadding: bookManager.dp(2)

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                background: bookManager.theme === "dark" ? Color.create("#121212") :
                            (bookManager.theme === "sepia" ? Color.create("#EADEC3") : Color.create("#FFFFFF"))
                topPadding: bookManager.dp(8)
                bottomPadding: bookManager.dp(8)
                leftPadding: bookManager.dp(10)
                rightPadding: bookManager.dp(10)
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                // Sentence preview & compact status on the left
                Container {
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    verticalAlignment: VerticalAlignment.Center
                    layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                    Label {
                        text: ttsManager.loading ?
                              (qsTr("Đang tải dữ liệu...") + Retranslate.onLanguageChanged) :
                              (ttsManager.currentSentenceText !== "" ? ("\"" + ttsManager.currentSentenceText + "\"") : qsTr("Libris TTS"))
                        textStyle.base: (bookManager.isPdf && !bookManager.isPdfReflow) ? SystemDefaults.TextStyles.BodyText : SystemDefaults.TextStyles.SmallText
                        textStyle.color: ttsManager.loading ? Color.create(bookManager.uiAccent) :
                                        (bookManager.theme === "dark" ? Color.create("#F5EFE6") :
                                         (bookManager.theme === "sepia" ? Color.create("#3E2D1D") : Color.create("#1C1916")))
                        textStyle.fontStyle: (bookManager.isPdf && !bookManager.isPdfReflow) ? FontStyle.Normal : FontStyle.Italic
                        multiline: true
                        autoSize.maxLineCount: (bookManager.isPdf && !bookManager.isPdfReflow) ? 4 : 2
                    }

                    Label {
                        topMargin: bookManager.dp(2)
                        text: (((bookManager.isPdf && !bookManager.isPdfReflow) ? (qsTr("Trang %1/%2").replace("%1", bookManager.currentChapterIndex).replace("%2", Math.max(1, bookManager.totalChapters)) + " • ") : "") +
                              (ttsManager.ttsProvider === "gemini" ?
                               (ttsManager.geminiVoice + " • " + ttsManager.geminiModel) :
                               ttsManager.ttsProvider === "espeak" ? ttsManager.voiceDisplayName :
                               (ttsManager.voiceDisplayName !== "" ? ttsManager.voiceDisplayName : qsTr("Google Dịch"))) +
                              " (" + (ttsManager.currentSentenceIndex + 1) + "/" + ttsManager.totalSentences + ")" +
                              (ttsManager.isSleepTimerActive ? (" • ⏱ " + ttsManager.sleepTimerDisplayStr) : "")) + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.color: bookManager.theme === "dark" ? Color.create("#9C9488") :
                                         (bookManager.theme === "sepia" ? Color.create("#665544") : Color.create("#635B51"))
                        autoSize.maxLineCount: 1
                    }
                }

                Button {
                    visible: bookManager.isPdf && !bookManager.isPdfReflow
                    verticalAlignment: VerticalAlignment.Center
                    leftMargin: bookManager.dp(6)
                    preferredHeight: bookManager.dp(42)
                    text: qsTr("OCR") + Retranslate.onLanguageChanged
                    onClicked: {
                        readerPage.getPdfOcrTextSheet().openForPage(bookManager.currentChapterIndex);
                    }
                }

                // Prev / Pause / Next directly beside preview text
                Button {
                    accessibility.name: qsTr("Trước") + Retranslate.onLanguageChanged
                    verticalAlignment: VerticalAlignment.Center
                    leftMargin: bookManager.dp(8)
                    preferredWidth: bookManager.dp(44)
                    minWidth: bookManager.dp(44)
                    maxWidth: bookManager.dp(44)
                    preferredHeight: bookManager.dp(42)
                    imageSource: bookManager.theme === "dark" ?
                                 "asset:///icons/ic_previous.png" :
                                 (bookManager.theme === "sepia" ? "asset:///icons/ic_previous_sepia.png" : "asset:///icons/ic_previous_dark.png")
                    onClicked: {
                        ttsManager.prevSentence();
                    }
                }

                Button {
                    accessibility.name: (ttsManager.playing ? qsTr("Tạm dừng") : qsTr("Phát tiếp")) + Retranslate.onLanguageChanged
                    verticalAlignment: VerticalAlignment.Center
                    leftMargin: bookManager.dp(4)
                    preferredWidth: bookManager.dp(46)
                    minWidth: bookManager.dp(46)
                    maxWidth: bookManager.dp(46)
                    preferredHeight: bookManager.dp(42)
                    text: ttsManager.playing ? "❚❚" : "▶"
                    appearance: ControlAppearance.Primary
                    onClicked: {
                        ttsManager.togglePlayPause();
                    }
                }

                Button {
                    accessibility.name: qsTr("Tiếp") + Retranslate.onLanguageChanged
                    verticalAlignment: VerticalAlignment.Center
                    leftMargin: bookManager.dp(4)
                    preferredWidth: bookManager.dp(44)
                    minWidth: bookManager.dp(44)
                    maxWidth: bookManager.dp(44)
                    preferredHeight: bookManager.dp(42)
                    imageSource: bookManager.theme === "dark" ?
                                 "asset:///icons/ic_next.png" :
                                 (bookManager.theme === "sepia" ? "asset:///icons/ic_next_sepia.png" : "asset:///icons/ic_next_dark.png")
                    onClicked: {
                        ttsManager.nextSentence();
                    }
                }

                // Settings & Close to the right of transport controls
                Button {
                    accessibility.name: qsTr("Cài đặt") + Retranslate.onLanguageChanged
                    verticalAlignment: VerticalAlignment.Center
                    leftMargin: bookManager.dp(6)
                    preferredWidth: bookManager.dp(44)
                    minWidth: bookManager.dp(44)
                    maxWidth: bookManager.dp(44)
                    preferredHeight: bookManager.dp(42)
                    imageSource: bookManager.theme === "dark" ?
                                 "asset:///icons/ic_settings.png" :
                                 (bookManager.theme === "sepia" ? "asset:///icons/ic_settings_sepia.png" : "asset:///icons/ic_settings_dark.png")
                    onClicked: {
                        readerPage.openSettingsSheet(true);
                    }
                }

                Button {
                    accessibility.name: qsTr("Đóng") + Retranslate.onLanguageChanged
                    verticalAlignment: VerticalAlignment.Center
                    leftMargin: bookManager.dp(4)
                    preferredWidth: bookManager.dp(42)
                    minWidth: bookManager.dp(42)
                    maxWidth: bookManager.dp(42)
                    preferredHeight: bookManager.dp(42)
                    imageSource: bookManager.theme === "dark" ?
                                 "asset:///icons/ic_clear.png" :
                                 (bookManager.theme === "sepia" ? "asset:///icons/ic_clear_sepia.png" : "asset:///icons/ic_clear_dark.png")
                    onClicked: {
                        ttsManager.stop();
                    }
                }
            }
        }

        // Dedicated reading progress bar across the screen (fills up according to readingProgress)
        Container {
            visible: bookManager.showFooterProgress && bookManager.showFooterProgressBar
            horizontalAlignment: HorizontalAlignment.Fill
            preferredHeight: 3
            minHeight: 3
            maxHeight: 3
            background: bookManager.theme == "dark" ? Color.create("#1F1B16") : 
                        (bookManager.theme == "sepia" ? Color.create("#E2D7C2") : Color.create("#E6DFD3"))

            layout: StackLayout {
                orientation: LayoutOrientation.LeftToRight
            }

            Container {
                verticalAlignment: VerticalAlignment.Fill
                background: bookManager.readingProgress >= 100 ? Color.create("#E6C07B") : Color.create("#D4A359")
                layoutProperties: StackLayoutProperties {
                    spaceQuota: Math.max(0.001, bookManager.readingProgress)
                }
            }
            Container {
                verticalAlignment: VerticalAlignment.Fill
                background: Color.Transparent
                layoutProperties: StackLayoutProperties {
                    spaceQuota: Math.max(0.001, 100 - bookManager.readingProgress)
                }
            }
        }

        Container {
            visible: (bookManager.showFooterChapter || bookManager.showFooterProgress || bookManager.showFooterBattery || bookManager.showFooterClock)
            horizontalAlignment: HorizontalAlignment.Fill
            preferredHeight: 1
            background: bookManager.theme == "dark" ? Color.create("#262626") :
                        (bookManager.theme == "sepia" ? Color.create("#DDD0B8") : Color.create("#D4CEC3"))
        }

        // Dedicated bottom progress & chapter status bar (NEVER overlaps reading content)
        Container {
            id: bottomStatusBar
            visible: !readerPage.searchOverlayOpen && (bookManager.showFooterChapter || bookManager.showFooterProgress || bookManager.showFooterBattery || bookManager.showFooterClock)
            horizontalAlignment: HorizontalAlignment.Fill
            preferredHeight: bookManager.dp(38)
            minHeight: bookManager.dp(36)
            maxHeight: bookManager.dp(48)
            background: bookManager.theme == "dark" ? Color.create("#000000") : 
                        (bookManager.theme == "sepia" ? Color.create("#F4ECD8") : Color.create("#FFFFFF"))
            leftPadding: bookManager.marginLeft
            rightPadding: bookManager.marginRight

            layout: StackLayout {
                orientation: LayoutOrientation.LeftToRight
            }

            Label {
                visible: bookManager.showFooterChapter
                rightMargin: 12
                verticalAlignment: VerticalAlignment.Center
                text: bookManager.isPdf
                      ? ((bookManager.currentPageInChapter >= 0 && bookManager.tocList.length >= 0) ? bookManager.currentChapterTitle : bookManager.currentBookTitle)
                      : bookManager.currentChapterTitle
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.color: bookManager.theme == "dark" ? Color.create("#AAAAAA") : Color.create("#403020")
                autoSize.maxLineCount: 1
                layoutProperties: StackLayoutProperties {
                    spaceQuota: 1.0
                }
            }

            Label {
                visible: bookManager.showFooterProgress
                verticalAlignment: VerticalAlignment.Center
                text: bookManager.isPdf ? 
                      ((qsTr("Trang ") + Retranslate.onLanguageChanged) + bookManager.currentPageInChapter + " / " + bookManager.totalPagesInChapter + " • " + bookManager.readingProgress + "%") :
                      (bookManager.totalPagesInChapter <= 1 && bookManager.currentChapterIndex === 0 && (bookManager.currentChapterTitle === qsTr("Bìa sách") || bookManager.currentChapterTitle === "Bìa sách") ?
                       ((qsTr("Bìa sách") + Retranslate.onLanguageChanged) + " • " + bookManager.readingProgress + "%") :
                       ((qsTr("Trang ") + Retranslate.onLanguageChanged) + bookManager.currentPageInChapter + " / " + bookManager.totalPagesInChapter + " • " + bookManager.readingProgress + "%" + (bookManager.showFooterTimeLeft && bookManager.totalPagesInChapter > bookManager.currentPageInChapter ? (" • ~" + Math.max(1, Math.round((bookManager.totalPagesInChapter - bookManager.currentPageInChapter) * 0.8)) + "m") : "")))
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.color: bookManager.readingProgress >= 100 ? (bookManager.theme == "dark" ? Color.create("#D9AB60") : Color.create("#8A5D16")) : (bookManager.theme == "dark" ? Color.White : (bookManager.theme == "sepia" ? Color.create("#403020") : Color.Black))
            }

            ImageView {
                visible: bookManager.showFooterBattery
                leftMargin: bookManager.dp(12)
                verticalAlignment: VerticalAlignment.Center
                preferredWidth: bookManager.dp(20)
                preferredHeight: bookManager.dp(20)
                opacity: 0.75
                imageSource: bookManager.theme === "dark" ? "asset:///icons/ic_bat.png" :
                             (bookManager.theme === "sepia" ? "asset:///icons/ic_bat_sepia.png" : "asset:///icons/ic_bat_dark.png")
            }

            Label {
                visible: bookManager.showFooterBattery
                leftMargin: 4
                verticalAlignment: VerticalAlignment.Center
                text: bookManager.batteryLevel + "%"
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.color: bookManager.theme == "dark" ? Color.create("#9C9488") : Color.create("#5C554C")
            }

            Label {
                visible: bookManager.showFooterClock
                leftMargin: 12
                verticalAlignment: VerticalAlignment.Center
                text: bookManager.currentTime
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.color: bookManager.theme == "dark" ? Color.create("#9C9488") : Color.create("#5C554C")
            }
        }

        // =====================================================================
        // QUICK Aa APPEARANCE HUD DRAWER (Text / Reflow & Native PDF)
        // =====================================================================
        Container {
            id: quickDisplayHud
            visible: !readerPage.fullscreenMode && readerPage.showDisplayHud && !ttsManager.active && !readerPage.searchOverlayOpen
            horizontalAlignment: HorizontalAlignment.Fill
            background: Color.create(bookManager.uiAccent)
            topPadding: bookManager.dp(2)

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                background: Color.create(bookManager.uiCard)
                topPadding: bookManager.dp(8)
                bottomPadding: bookManager.dp(8)
                leftPadding: bookManager.dp(10)
                rightPadding: bookManager.dp(10)
                layout: StackLayout { orientation: LayoutOrientation.TopToBottom }

                // 1. Text / EPUB / PDF Reflow HUD (Single Sleek Row of Native Buttons)
                Container {
                    visible: !bookManager.isPdf || bookManager.isPdfReflow
                    horizontalAlignment: HorizontalAlignment.Fill
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    // 1. Unified 3-Mode Theme Popup Trigger Button
                    Button {
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: readerPage.showThemePopup ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (readerPage.showThemePopup || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_palette_dark.png" : "asset:///icons/ic_palette.png"
                        onClicked: {
                            readerPage.showFontPopup = false;
                            readerPage.showLayoutPopup = false;
                            readerPage.showThemePopup = !readerPage.showThemePopup;
                        }
                    }

                    // 2. Typography Popup Trigger (font family + size)
                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: readerPage.showFontPopup ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (readerPage.showFontPopup || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_typo_dark.png" : "asset:///icons/ic_typo.png"
                        onClicked: {
                            readerPage.showThemePopup = false;
                            readerPage.showLayoutPopup = false;
                            readerPage.showFontPopup = !readerPage.showFontPopup;
                        }
                    }

                    // 3. Reading Layout Popup Trigger (mode / columns / line spacing)
                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: readerPage.showLayoutPopup ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (readerPage.showLayoutPopup || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_layout_dark.png" : "asset:///icons/ic_layout.png"
                        onClicked: {
                            readerPage.showThemePopup = false;
                            readerPage.showFontPopup = false;
                            readerPage.showLayoutPopup = !readerPage.showLayoutPopup;
                        }
                    }

                    // 4. Warm Night Filter Icon
                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: bookManager.warmFilterEnabled ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (bookManager.warmFilterEnabled || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_warm_sun_dark.png" : "asset:///icons/ic_warm_sun.png"
                        onClicked: { bookManager.toggleWarmFilter(); }
                    }

                    // 5. Full Settings Icon
                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        imageSource: bookManager.appTheme === "dark" ?
                                     "asset:///icons/ic_settings.png" : "asset:///icons/ic_settings_dark.png"
                        onClicked: {
                            readerPage.showDisplayHud = false;
                            readerPage.openSettingsSheet(false);
                        }
                    }
                }

                // 2. Native PDF HUD Controls (Single Compact Row of Native Icon Buttons)
                Container {
                    visible: bookManager.isPdf && !bookManager.isPdfReflow
                    horizontalAlignment: HorizontalAlignment.Fill
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    Button {
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: bookManager.isPdfInverted ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (bookManager.isPdfInverted || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_theme_dark.png" : "asset:///icons/ic_theme.png"
                        onClicked: { bookManager.togglePdfInvert(); }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: bookManager.isPdfAutoCrop ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (bookManager.isPdfAutoCrop || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_crop_dark.png" : "asset:///icons/ic_crop.png"
                        onClicked: {
                            bookManager.togglePdfAutoCrop();
                            readerToast.body = bookManager.isPdfAutoCrop ?
                                               (qsTr("Đã bật cắt lề trắng PDF") + Retranslate.onLanguageChanged) :
                                               (qsTr("Đã tắt cắt lề trắng PDF") + Retranslate.onLanguageChanged);
                            readerToast.show();
                        }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        imageSource: bookManager.appTheme === "dark" ?
                                     "asset:///icons/ic_rotate.png" : "asset:///icons/ic_rotate_dark.png"
                        onClicked: { bookManager.rotatePdf(); }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        visible: bookManager.pdfHasOcr || bookManager.hasPdfText
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        imageSource: bookManager.appTheme === "dark" ?
                                     "asset:///icons/ic_text_mode.png" : "asset:///icons/ic_text_mode_dark.png"
                        onClicked: {
                            readerPage.showDisplayHud = false;
                            bookManager.togglePdfReflow();
                        }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        visible: bookManager.isPdf && !bookManager.isPdfReflow
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        imageSource: bookManager.appTheme === "dark" ?
                                     "asset:///icons/ic_highlight.png" : "asset:///icons/ic_highlight_dark.png"
                        onClicked: {
                            readerPage.showDisplayHud = false;
                            readerPage.getPdfOcrTextSheet().openForPage(bookManager.currentChapterIndex);
                        }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        visible: bookManager.pdfHasOcr || bookManager.hasPdfText
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        imageSource: bookManager.appTheme === "dark" ?
                                     "asset:///icons/ic_tts.png" : "asset:///icons/ic_tts_dark.png"
                        onClicked: {
                            readerPage.showDisplayHud = false;
                            bookManager.toggleTts();
                        }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        appearance: bookManager.warmFilterEnabled ? ControlAppearance.Primary : ControlAppearance.Default
                        imageSource: (bookManager.warmFilterEnabled || bookManager.appTheme === "light") ?
                                     "asset:///icons/ic_warm_sun_dark.png" : "asset:///icons/ic_warm_sun.png"
                        onClicked: { bookManager.toggleWarmFilter(); }
                    }

                    Button {
                        leftMargin: bookManager.dp(6)
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        preferredHeight: bookManager.dp(44)
                        imageSource: bookManager.appTheme === "dark" ?
                                     "asset:///icons/ic_settings.png" : "asset:///icons/ic_settings_dark.png"
                        onClicked: {
                            readerPage.showDisplayHud = false;
                            readerPage.openSettingsSheet(false);
                        }
                    }
                }

                // 3. Per-Format Screen Brightness Slider (All Formats)
                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topMargin: bookManager.dp(8)
                    preferredHeight: 1
                    background: Color.create(bookManager.uiHairline)
                }

                Container {
                    horizontalAlignment: HorizontalAlignment.Fill
                    topPadding: bookManager.dp(6)
                    layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                    Label {
                        verticalAlignment: VerticalAlignment.Center
                        rightMargin: bookManager.dp(8)
                        text: (qsTr("Độ sáng") + (bookManager.currentFormat !== "" ? (" (" + bookManager.currentFormat.toUpperCase() + ")") : "")) + Retranslate.onLanguageChanged
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.fontWeight: FontWeight.Bold
                        textStyle.color: Color.create(bookManager.uiMuted)
                    }

                    Slider {
                        id: hudBrightnessSlider
                        layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                        verticalAlignment: VerticalAlignment.Center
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

                    Label {
                        leftMargin: bookManager.dp(8)
                        verticalAlignment: VerticalAlignment.Center
                        minWidth: bookManager.dp(42)
                        text: bookManager.readerBrightness + "%"
                        textStyle.base: SystemDefaults.TextStyles.SmallText
                        textStyle.fontWeight: FontWeight.Bold
                        textStyle.textAlign: TextAlign.Right
                        textStyle.color: Color.create(bookManager.uiAccent)
                    }
                }
            }
        }

        // =====================================================================
        // HANDS-FREE AUTO-SCROLL TELEPROMPTER CONTROL BAR
        // =====================================================================
        Container {
            id: autoScrollControlPanel
            visible: readerPage.autoScrollActive && !ttsManager.active && !readerPage.showDisplayHud && !readerPage.showLayoutPopup && !readerPage.showFontPopup && !readerPage.showThemePopup
            horizontalAlignment: HorizontalAlignment.Fill
            background: Color.create(bookManager.uiAccent)
            topPadding: bookManager.dp(2)

            Container {
                horizontalAlignment: HorizontalAlignment.Fill
                background: bookManager.theme === "dark" ? Color.create("#121212") :
                            (bookManager.theme === "sepia" ? Color.create("#EADEC3") : Color.create("#FFFFFF"))
                topPadding: bookManager.dp(6)
                bottomPadding: bookManager.dp(6)
                leftPadding: bookManager.dp(12)
                rightPadding: bookManager.dp(12)
                layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

                Label {
                    verticalAlignment: VerticalAlignment.Center
                    layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                    text: (qsTr("Tự cuộn") + " • " + readerPage.autoScrollSpeed + "x") + Retranslate.onLanguageChanged
                    textStyle.base: SystemDefaults.TextStyles.SmallText
                    textStyle.fontWeight: FontWeight.W500
                    textStyle.color: bookManager.theme === "dark" ? Color.create("#D9AB60") :
                                     (bookManager.theme === "sepia" ? Color.create("#3E2D1D") : Color.create("#1C1916"))
                }

                Button {
                    text: "−"
                    preferredWidth: bookManager.dp(44)
                    preferredHeight: bookManager.dp(38)
                    verticalAlignment: VerticalAlignment.Center
                    enabled: readerPage.autoScrollSpeed > 1
                    onClicked: {
                        readerPage.autoScrollSpeed = Math.max(1, readerPage.autoScrollSpeed - 1);
                    }
                }

                Button {
                    leftMargin: bookManager.dp(6)
                    text: "+"
                    preferredWidth: bookManager.dp(44)
                    preferredHeight: bookManager.dp(38)
                    verticalAlignment: VerticalAlignment.Center
                    enabled: readerPage.autoScrollSpeed < 5
                    onClicked: {
                        readerPage.autoScrollSpeed = Math.min(5, readerPage.autoScrollSpeed + 1);
                    }
                }

                Button {
                    leftMargin: bookManager.dp(8)
                    text: qsTr("Dừng") + Retranslate.onLanguageChanged
                    preferredHeight: bookManager.dp(38)
                    verticalAlignment: VerticalAlignment.Center
                    onClicked: {
                        readerPage.autoScrollActive = false;
                        autoScrollTimer.stop();
                    }
                }
            }
        }

        // =====================================================================
        // COMPACT PAGE / CHAPTER SCRUBBER BAR (Visible with chrome)
        // =====================================================================
        Container {
            id: scrubberBar
            visible: !readerPage.fullscreenMode && !readerPage.showDisplayHud && !ttsManager.active && !readerPage.searchOverlayOpen
            horizontalAlignment: HorizontalAlignment.Fill
            background: bookManager.theme === "dark" ? Color.create("#121212") :
                        (bookManager.theme === "sepia" ? Color.create("#EADEC3") : Color.create("#FFFFFF"))
            topPadding: bookManager.dp(4)
            bottomPadding: bookManager.dp(4)
            leftPadding: bookManager.dp(10)
            rightPadding: bookManager.dp(10)
            layout: StackLayout { orientation: LayoutOrientation.LeftToRight }

            ImageButton {
                accessibility.name: qsTr("Chương trước") + Retranslate.onLanguageChanged
                verticalAlignment: VerticalAlignment.Center
                preferredWidth: bookManager.dp(48)
                preferredHeight: bookManager.dp(48)
                defaultImageSource: bookManager.theme === "dark" ? "asset:///icons/ic_previous.png" :
                                    (bookManager.theme === "sepia" ? "asset:///icons/ic_previous_sepia.png" : "asset:///icons/ic_previous_dark.png")
                pressedImageSource: bookManager.theme === "dark" ? "asset:///icons/ic_previous.png" :
                                    (bookManager.theme === "sepia" ? "asset:///icons/ic_previous_sepia.png" : "asset:///icons/ic_previous_dark.png")
                onClicked: { bookManager.prevChapter(); }
            }

            Slider {
                id: pageScrubberSlider
                verticalAlignment: VerticalAlignment.Center
                layoutProperties: StackLayoutProperties { spaceQuota: 1.0 }
                fromValue: 1
                toValue: 2
                value: 1
                onImmediateValueChanged: {
                    if (readerPage.isScrubSyncing) return;
                    var target = Math.max(1, Math.round(immediateValue));
                    scrubReadoutLabel.text = (bookManager.isPdf && !bookManager.isPdfReflow) ?
                                             (target + "/" + Math.max(1, bookManager.totalChapters)) :
                                             (target + "/" + Math.max(1, bookManager.totalPagesInChapter));
                }
                onValueChanged: {
                    if (readerPage.isScrubSyncing) return;
                    readerPage.pushJumpHistory();
                    var target = Math.max(1, Math.round(value));
                    if (bookManager.isPdf && !bookManager.isPdfReflow) {
                        if (target !== bookManager.currentChapterIndex) {
                            bookManager.goToChapter(target);
                        }
                    } else {
                        var tot = Math.max(1, bookManager.totalPagesInChapter);
                        var pct = (tot > 1) ? ((target - 1) / (tot - 1)) : 0.0;
                        webView.evaluateJavaScript("if (typeof readingMode !== 'undefined' && readingMode === 'scroll') { var vp = document.getElementById('reader-viewport'); if (vp) { var maxS = Math.max(0, vp.scrollHeight - vp.clientHeight); vp.scrollTop = Math.round(maxS * " + pct + "); updatePageInfo(); } } else if (typeof goToPage === 'function') { goToPage(" + target + "); }");
                    }
                }
            }

            Label {
                id: scrubReadoutLabel
                leftMargin: bookManager.dp(6)
                rightMargin: bookManager.dp(6)
                verticalAlignment: VerticalAlignment.Center
                text: (bookManager.isPdf && !bookManager.isPdfReflow) ?
                      (bookManager.currentChapterIndex + "/" + Math.max(1, bookManager.totalChapters)) :
                      (bookManager.currentPageInChapter + "/" + Math.max(1, bookManager.totalPagesInChapter))
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.fontWeight: FontWeight.W500
                textStyle.color: bookManager.theme === "dark" ? Color.create("#D9AB60") :
                                 (bookManager.theme === "sepia" ? Color.create("#3E2D1D") : Color.create("#1C1916"))
            }

            ImageButton {
                accessibility.name: qsTr("Chương sau") + Retranslate.onLanguageChanged
                verticalAlignment: VerticalAlignment.Center
                preferredWidth: bookManager.dp(48)
                preferredHeight: bookManager.dp(48)
                defaultImageSource: bookManager.theme === "dark" ? "asset:///icons/ic_next.png" :
                                    (bookManager.theme === "sepia" ? "asset:///icons/ic_next_sepia.png" : "asset:///icons/ic_next_dark.png")
                pressedImageSource: bookManager.theme === "dark" ? "asset:///icons/ic_next.png" :
                                    (bookManager.theme === "sepia" ? "asset:///icons/ic_next_sepia.png" : "asset:///icons/ic_next_dark.png")
                onClicked: { bookManager.nextChapter(); }
            }
        }

    }

    function applyStyleLive() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) return;
        var darkFg = bookManager.darkTextTone === "dim" ? "#8E887D" : (bookManager.darkTextTone === "soft" ? "#B8B2A6" : "#DDDDDD");
        var bg = bookManager.theme === "dark" ? "#000000" : (bookManager.theme === "sepia" ? "#F4ECD8" : "#FFFFFF");
        var fg = bookManager.theme === "dark" ? darkFg : (bookManager.theme === "sepia" ? "#3E2D1D" : "#111111");
        var fs = bookManager.fontSize;
        var fontFaceCss = bookManager.currentFontFaceCss();
        var fontCss = bookManager.currentFontCss();
        var extra = "";
        if (bookManager.theme === "dark") {
            extra = ".banner, div[class*='box'], div[class*='frame'], div[class*='card'], blockquote { background-color: #1A1A1A !important; border: 1px solid #444 !important; border-radius: 10px; color: #DDD !important; } " +
                    ".banner *, div[class*='box'] * { color: inherit; } " +
                    "font[color='#000000'], font[color='black'], font[color='#111111'] { color: inherit !important; } " +
                    "hr, .divider { border-color: #444 !important; background-color: #444 !important; } ";
        } else if (bookManager.theme === "sepia") {
            extra = ".banner, div[class*='box'], div[class*='frame'], div[class*='card'], blockquote { background-color: #EADFC8 !important; border: 1px solid #C0B098 !important; border-radius: 10px; color: #3E2D1D !important; } " +
                    ".banner *, div[class*='box'] * { color: inherit; } " +
                    "font[color='#000000'], font[color='black'] { color: inherit !important; } ";
        }
        var lh = bookManager.lineSpacing === "tight" ? 1.35 : (bookManager.lineSpacing === "loose" ? 2.0 : 1.65);
        var pTop = bookManager.marginTop;
        var pBottom = bookManager.marginBottom;
        var pLeft = bookManager.marginLeft;
        var pRight = bookManager.marginRight;
        var pIndent = bookManager.paragraphIndent === "none" ? "0" : (bookManager.paragraphIndent === "deep" ? "2.2em" : "1.5em");
        var pSpace = bookManager.paragraphSpacing === "compact" ? "0.25em 0" : (bookManager.paragraphSpacing === "wide" ? "1.0em 0" : "0.5em 0");
        var hlCss = "#reader-viewport mark.libris-highlight { cursor: pointer; border-radius: 3px; padding: 1px 2px; text-decoration: none !important; } " +
                    "#reader-viewport mark.libris-highlight * { color: inherit !important; background-color: transparent !important; } " +
                    (bookManager.theme === "dark" ?
                     "#reader-viewport mark.libris-highlight.libris-hl-yellow { background-color: rgba(250, 204, 21, 0.38) !important; color: #FEF08A !important; border-bottom: 2px solid #FACC15 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-green { background-color: rgba(34, 197, 94, 0.38) !important; color: #BBF7D0 !important; border-bottom: 2px solid #4ADE80 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-blue { background-color: rgba(56, 189, 248, 0.38) !important; color: #BAE6FD !important; border-bottom: 2px solid #38BDF8 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-pink { background-color: rgba(244, 114, 182, 0.40) !important; color: #FBCFE8 !important; border-bottom: 2px solid #F472B6 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-orange { background-color: rgba(251, 146, 60, 0.40) !important; color: #FED7AA !important; border-bottom: 2px solid #FB923C !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-purple { background-color: rgba(192, 132, 252, 0.40) !important; color: #E9D5FF !important; border-bottom: 2px solid #C084FC !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-red { background-color: rgba(248, 113, 113, 0.42) !important; color: #FECACA !important; border-bottom: 2px solid #F87171 !important; } " :
                     "#reader-viewport mark.libris-highlight.libris-hl-yellow { background-color: #FDE047 !important; color: #1E293B !important; border-bottom: 2px solid #CA8A04 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-green { background-color: #86EFAC !important; color: #064E3B !important; border-bottom: 2px solid #16A34A !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-blue { background-color: #7DD3FC !important; color: #0C4A6E !important; border-bottom: 2px solid #0284C7 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-pink { background-color: #F9A8D4 !important; color: #831843 !important; border-bottom: 2px solid #DB2777 !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-orange { background-color: #FDBA74 !important; color: #7C2D12 !important; border-bottom: 2px solid #EA580C !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-purple { background-color: #D8B4FE !important; color: #4C1D95 !important; border-bottom: 2px solid #9333EA !important; } " +
                     "#reader-viewport mark.libris-highlight.libris-hl-red { background-color: #FCA5A5 !important; color: #7F1D1D !important; border-bottom: 2px solid #DC2626 !important; } ");
        var bodyCss = "body { background-color: " + bg + " !important; color: " + fg + " !important; font-size: " + fs + "px; font-weight: " + bookManager.readerFontWeight + "; line-height: " + lh + "; " + fontCss + "} " +
                      "p:not([class]) { text-indent: " + pIndent + "; margin: " + pSpace + "; } " +
                      "p, li { text-align: " + (bookManager.textAlign ? bookManager.textAlign : "justify") + " !important; } " + hlCss;
        var js = "(function() { " +
                 "  var styleEl = document.getElementById('dynamic-theme-style'); " +
                 "  if (!styleEl) { " +
                 "    styleEl = document.createElement('style'); " +
                 "    styleEl.id = 'dynamic-theme-style'; " +
                 "    document.head.appendChild(styleEl); " +
                 "  } " +
                 "  styleEl.innerHTML = " + JSON.stringify(fontFaceCss + bodyCss + extra) + "; " +
                 "  var vp = document.getElementById('reader-viewport'); " +
                 "  if (vp) { " +
                 "    vp.style.padding = '" + pTop + "px " + pRight + "px " + pBottom + "px " + pLeft + "px'; " +
                 "    if (typeof readingMode === 'undefined' || readingMode === 'paged') { " +
                 "      var w = window.innerWidth || document.documentElement.clientWidth || (vp ? vp.clientWidth : 0) || 720; " +
                 "      var gap = " + (pLeft + pRight) + "; " +
                 "      var twoCol = (typeof isTwoColMode !== 'undefined' && isTwoColMode); " +
                 "      var colW = twoCol ? Math.max(100, Math.floor((w - gap - gap) / 2)) : Math.max(100, w - gap); " +
                 "      vp.style.webkitColumnWidth = colW + 'px'; " +
                 "      vp.style.columnWidth = colW + 'px'; " +
                 "      vp.style.webkitColumnGap = gap + 'px'; " +
                 "      vp.style.columnGap = gap + 'px'; " +
                 "      vp.dataset.colConfigured = '1'; " +
                 "      vp.dataset.lastWidth = w; " +
                 "    } " +
                 "  } " +
                 "  if (typeof updatePageInfo === 'function') updatePageInfo(); " +
                 "})();";
        webView.evaluateJavaScript(js);
        applyBionicLive();
    }

    function applyBionicLive() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) return;
        var enable = bookManager.bionicReading ? "true" : "false";
        var bjs = "(function(){ var on=" + enable + "; var vp=document.getElementById('reader-viewport')||document.body; if(!vp)return;" +
                  "if(!on){ var bs=vp.querySelectorAll('b.libris-bionic'); for(var i=0;i<bs.length;i++){ var b=bs[i]; b.parentNode.replaceChild(document.createTextNode(b.textContent),b); } vp.normalize(); return; }" +
                  "if(vp.querySelector('b.libris-bionic')) return;" +
                  "var w=document.createTreeWalker(vp,NodeFilter.SHOW_TEXT,null,false); var nodes=[]; var n;" +
                  "while(n=w.nextNode()){ var p=n.parentNode; if(!p)continue; var tag=p.tagName; if(tag==='SCRIPT'||tag==='STYLE'||tag==='B'||tag==='STRONG'||tag==='MARK')continue; if(n.nodeValue&&n.nodeValue.trim().length>2)nodes.push(n); }" +
                  "for(var j=0;j<nodes.length;j++){ var tn=nodes[j]; var txt=tn.nodeValue; var parts=txt.split(/(\\s+)/); var frag=document.createDocumentFragment();" +
                  "for(var k=0;k<parts.length;k++){ var s=parts[k]; if(!s)continue; if(/^\\s+$/.test(s)||s.length<3){ frag.appendChild(document.createTextNode(s)); } else { var cut=Math.ceil(s.length*0.45); var b=document.createElement('b'); b.className='libris-bionic'; b.appendChild(document.createTextNode(s.slice(0,cut))); frag.appendChild(b); frag.appendChild(document.createTextNode(s.slice(cut))); } }" +
                  "tn.parentNode.replaceChild(frag,tn); } })();";
        webView.evaluateJavaScript(bjs);
    }

    function isMangaRtlPaged() {
        return bookManager.currentFormat === "cbz" && bookManager.mangaRtlMode;
    }

    function initFocus() {
        if (_settingsSheetVisible || _noteSheetVisible || _dictSheetVisible) return;
        readerRootContainer.requestFocus();
        if (initialFocusTimer) {
            initialFocusTimer.start();
        }
    }

    function accumulateScroll(deltaY) {
        scrollByDelta(deltaY);
    }

    function flushPendingScroll() {
    }

    function handleKbdTouch(event) {
        var now = new Date().getTime();
        var t = event.touchType;
        var curY = event.screenY;
        var curX = event.screenX;
        var fid = (event.fingerId !== undefined) ? event.fingerId : 0;

        // Deduplicate events that bubble from child controls in the same tick (< 20ms)
        if (readerRootContainer.lastKbdFingerId === fid &&
            readerRootContainer.lastKbdTouchType === t &&
            Math.abs(readerRootContainer.lastKbdTouchY - curY) < 0.01 &&
            Math.abs(readerRootContainer.lastKbdTouchX - curX) < 0.01 &&
            (now - readerRootContainer.lastKbdTouchTime < 20)) {
            return;
        }
        readerRootContainer.lastKbdFingerId = fid;
        readerRootContainer.lastKbdTouchType = t;
        readerRootContainer.lastKbdTouchY = curY;
        readerRootContainer.lastKbdTouchX = curX;
        readerRootContainer.lastKbdTouchTime = now;

        // When inline search overlay is open, Passport touch keyboard swipes up/down through results
        if (readerPage.searchOverlayOpen) {
            if (t === 0) {
                readerRootContainer.kbdSearchAccumY = 0;
                readerRootContainer.kbdTouchLastY = curY;
                readerRootContainer.kbdTouchLastX = curX;
            } else if (t === 1) {
                if (readerRootContainer.kbdTouchLastY > 0) {
                    var sY = curY - readerRootContainer.kbdTouchLastY;
                    if (sY > 80) sY = 80;
                    else if (sY < -80) sY = -80;
                    readerRootContainer.kbdSearchAccumY += sY;
                    if (readerRootContainer.kbdSearchAccumY >= 65) {
                        readerRootContainer.kbdSearchAccumY = 0;
                        readerPage.searchMoveSelection(+1);
                    } else if (readerRootContainer.kbdSearchAccumY <= -65) {
                        readerRootContainer.kbdSearchAccumY = 0;
                        readerPage.searchMoveSelection(-1);
                    }
                }
                readerRootContainer.kbdTouchLastY = curY;
                readerRootContainer.kbdTouchLastX = curX;
            } else {
                readerRootContainer.kbdSearchAccumY = 0;
                readerRootContainer.kbdTouchLastY = 0;
                readerRootContainer.kbdTouchLastX = 0;
            }
            return;
        }

        // TouchType: 0 = Down, 1 = Move, 2 = Up, 3 = Cancel
        if (t === 0) {
            if (readerRootContainer.kbdF0Id === -1 || readerRootContainer.kbdF0Id === fid) {
                readerRootContainer.kbdF0Id = fid;
                readerRootContainer.kbdF0X = curX;
                readerRootContainer.kbdF0Y = curY;
                readerRootContainer.kbdF0StartX = curX;
                readerRootContainer.kbdF0StartY = curY;
            } else if (readerRootContainer.kbdF1Id === -1 || readerRootContainer.kbdF1Id === fid) {
                readerRootContainer.kbdF1Id = fid;
                readerRootContainer.kbdF1X = curX;
                readerRootContainer.kbdF1Y = curY;
                readerRootContainer.kbdF1StartX = curX;
                readerRootContainer.kbdF1StartY = curY;
            }

            if (readerRootContainer.kbdF0Id !== -1 && readerRootContainer.kbdF1Id !== -1) {
                // Two fingers present: prepare pinch candidate without halting active scroll until real pinch is confirmed
                readerRootContainer.kbdPinchConfirmed = false;
                readerRootContainer.kbdF0StartX = readerRootContainer.kbdF0X;
                readerRootContainer.kbdF0StartY = readerRootContainer.kbdF0Y;
                readerRootContainer.kbdF1StartX = readerRootContainer.kbdF1X;
                readerRootContainer.kbdF1StartY = readerRootContainer.kbdF1Y;
                readerRootContainer.kbdPinchStartDist = Math.sqrt(
                    Math.pow(readerRootContainer.kbdF1X - readerRootContainer.kbdF0X, 2) +
                    Math.pow(readerRootContainer.kbdF1Y - readerRootContainer.kbdF0Y, 2)
                );
                readerRootContainer.kbdPinchStartFontSize = bookManager.fontSize;
                if (bookManager.isPdf && !bookManager.isPdfReflow) {
                    readerRootContainer.kbdPinchStartScale = pdfScrollView.gpuZoomScale;
                } else if (bookManager.currentFormat === "cbz") {
                    readerRootContainer.kbdPinchStartScale = readerPage.cbzZoomScale;
                } else {
                    readerRootContainer.kbdPinchStartScale = 1.0;
                }
                readerRootContainer.kbdPinchLastScale = readerRootContainer.kbdPinchStartScale;
                return;
            }

            if (now < readerRootContainer.kbdPinchCooldownUntil) {
                return;
            }
            readerRootContainer.kbdPrimaryId = fid;
            readerRootContainer.kbdPinchConfirmed = false;
            readerRootContainer.kbdTouchStartY = curY;
            readerRootContainer.kbdTouchStartX = curX;
            readerRootContainer.kbdTouchLastY = curY;
            readerRootContainer.kbdTouchLastX = curX;
            readerRootContainer.kbdTouchAccumY = 0;
            readerRootContainer.kbdTouchAccumX = 0;
            readerRootContainer.kbdPageTurnedInGesture = false;
            readerRootContainer.kbdVelocityX = 0;
            readerRootContainer.kbdVelocityY = 0;
            readerRootContainer.kbdLastMoveTime = now;
            inertiaTimer.stop();
        } else if (t === 1) {
            if (fid === readerRootContainer.kbdF0Id) {
                readerRootContainer.kbdF0X = curX;
                readerRootContainer.kbdF0Y = curY;
            } else if (fid === readerRootContainer.kbdF1Id) {
                readerRootContainer.kbdF1X = curX;
                readerRootContainer.kbdF1Y = curY;
            } else if (readerRootContainer.kbdF0Id === -1) {
                readerRootContainer.kbdF0Id = fid;
                readerRootContainer.kbdF0X = curX;
                readerRootContainer.kbdF0Y = curY;
                readerRootContainer.kbdF0StartX = curX;
                readerRootContainer.kbdF0StartY = curY;
                if (readerRootContainer.kbdPrimaryId === -1) {
                    readerRootContainer.kbdPrimaryId = fid;
                }
            }

            if (readerRootContainer.kbdF0Id !== -1 && readerRootContainer.kbdF1Id !== -1) {
                var dist = Math.sqrt(
                    Math.pow(readerRootContainer.kbdF1X - readerRootContainer.kbdF0X, 2) +
                    Math.pow(readerRootContainer.kbdF1Y - readerRootContainer.kbdF0Y, 2)
                );

                if (!readerRootContainer.kbdPinchConfirmed) {
                    if (readerRootContainer.kbdPinchStartDist < 40) {
                        if (dist >= 40) {
                            readerRootContainer.kbdF0StartX = readerRootContainer.kbdF0X;
                            readerRootContainer.kbdF0StartY = readerRootContainer.kbdF0Y;
                            readerRootContainer.kbdF1StartX = readerRootContainer.kbdF1X;
                            readerRootContainer.kbdF1StartY = readerRootContainer.kbdF1Y;
                            readerRootContainer.kbdPinchStartDist = dist;
                        }
                    } else {
                        var v0x = readerRootContainer.kbdF0X - readerRootContainer.kbdF0StartX;
                        var v0y = readerRootContainer.kbdF0Y - readerRootContainer.kbdF0StartY;
                        var v1x = readerRootContainer.kbdF1X - readerRootContainer.kbdF1StartX;
                        var v1y = readerRootContainer.kbdF1Y - readerRootContainer.kbdF1StartY;
                        var m0 = Math.sqrt(v0x * v0x + v0y * v0y);
                        var m1 = Math.sqrt(v1x * v1x + v1y * v1y);
                        var dot = v0x * v1x + v0y * v1y;
                        var rawDeltaDist = dist - readerRootContainer.kbdPinchStartDist;
                        var deltaXSpan = Math.abs(readerRootContainer.kbdF1X - readerRootContainer.kbdF0X) -
                                         Math.abs(readerRootContainer.kbdF1StartX - readerRootContainer.kbdF0StartX);

                        // Confirm pinch ONLY when both fingers actively move opposite horizontally/diagonally;
                        // blocks alternating thumb scrolling ("one up, one down") & parallel scrolling.
                        if (m0 >= 16 && m1 >= 16 &&
                            dot < -0.15 * m0 * m1 &&
                            Math.abs(rawDeltaDist) >= 70 &&
                            Math.abs(deltaXSpan) >= 48) {
                            readerRootContainer.kbdPinchConfirmed = true;
                            readerRootContainer.kbdPinchStartDist = dist;
                            readerRootContainer.kbdPinchStartFontSize = bookManager.fontSize;
                            readerRootContainer.kbdPageTurnedInGesture = true;
                            if (bookManager.isPdf && !bookManager.isPdfReflow) {
                                var initVa = pdfScrollView.viewableArea;
                                var initS = Math.max(1.0, pdfScrollView.contentScale);
                                if (initVa.width > 10 && initVa.height > 10) {
                                    readerRootContainer.kbdPinchCenterX = initVa.x / initS + initVa.width * 0.5;
                                    readerRootContainer.kbdPinchCenterY = initVa.y / initS + initVa.height * 0.5;
                                } else {
                                    readerRootContainer.kbdPinchCenterX = 0;
                                    readerRootContainer.kbdPinchCenterY = 0;
                                }
                            }
                            inertiaTimer.stop();
                            return;
                        }
                    }
                }

                if (readerRootContainer.kbdPinchConfirmed) {
                    var deltaDist = dist - readerRootContainer.kbdPinchStartDist;
                    var ratio = dist / readerRootContainer.kbdPinchStartDist;

                    if (bookManager.isPdf && !bookManager.isPdfReflow) {
                        var targetPdfScale = Math.max(1.0, Math.min(5.0, readerRootContainer.kbdPinchStartScale * ratio));
                        if (targetPdfScale <= 1.02) targetPdfScale = 1.0;
                        if (Math.abs(targetPdfScale - readerRootContainer.kbdPinchLastScale) >= 0.04 ||
                            (targetPdfScale === 1.0 && readerRootContainer.kbdPinchLastScale > 1.0)) {
                            readerRootContainer.kbdPinchLastScale = targetPdfScale;
                            pdfScrollView.setGpuZoom(targetPdfScale);
                            readerToast.body = qsTr("Thu phóng: %1%").arg(Math.round(targetPdfScale * 100)) + Retranslate.onLanguageChanged;
                            readerToast.show();
                        }
                    } else if (bookManager.currentFormat === "cbz") {
                        var targetCbz = Math.max(1.0, Math.min(3.5, readerRootContainer.kbdPinchStartScale * ratio));
                        if (targetCbz < 1.05) targetCbz = 1.0;
                        if (Math.abs(targetCbz - readerRootContainer.kbdPinchLastScale) >= 0.05 || (targetCbz === 1.0 && readerRootContainer.kbdPinchLastScale > 1.0)) {
                            readerRootContainer.kbdPinchLastScale = targetCbz;
                            readerPage.cbzZoomScale = targetCbz;
                            readerPage.applyCbzZoom(targetCbz);
                            readerToast.body = qsTr("Thu phóng: %1%").arg(Math.round(targetCbz * 100)) + Retranslate.onLanguageChanged;
                            readerToast.show();
                        }
                    } else {
                        var stepFs = Math.round(deltaDist / 45);
                        var targetFs = Math.max(10, Math.min(36, readerRootContainer.kbdPinchStartFontSize + stepFs));
                        if (targetFs !== bookManager.fontSize) {
                            bookManager.setFontSize(targetFs);
                            readerToast.body = qsTr("Cỡ chữ: ") + targetFs + " px";
                            readerToast.show();
                        }
                    }
                    return;
                }
            }

            if (readerRootContainer.kbdPinchConfirmed || now < readerRootContainer.kbdPinchCooldownUntil) {
                return;
            }

            // Isolate single-finger scroll/swipe strictly to kbdPrimaryId so alternating fingers never jump
            if (readerRootContainer.kbdPrimaryId !== -1 && fid !== readerRootContainer.kbdPrimaryId) {
                return;
            }

            var dt = now - readerRootContainer.kbdLastMoveTime;
            dt = Math.max(8, Math.min(60, dt));
            readerRootContainer.kbdLastMoveTime = now;

            if (readerRootContainer.kbdTouchLastY <= 0) {
                readerRootContainer.kbdTouchLastY = curY;
                readerRootContainer.kbdTouchLastX = curX;
                return;
            }

            var stepY = curY - readerRootContainer.kbdTouchLastY;
            var stepX = curX - readerRootContainer.kbdTouchLastX;
            readerRootContainer.kbdTouchLastY = curY;
            readerRootContainer.kbdTouchLastX = curX;

            if (stepY > 160) stepY = 160;
            else if (stepY < -160) stepY = -160;
            if (stepX > 120) stepX = 120;
            else if (stepX < -120) stepX = -120;

            // Velocity tracking for kinetic momentum coasting
            if (Math.abs(stepY) >= 1) {
                var instVelocityY = Math.max(-4.0, Math.min(4.0, -stepY / dt));
                readerRootContainer.kbdVelocityY = 0.60 * instVelocityY + 0.40 * readerRootContainer.kbdVelocityY;
            }
            if (Math.abs(stepX) >= 1) {
                var instVelocityX = Math.max(-4.0, Math.min(4.0, -stepX / dt));
                readerRootContainer.kbdVelocityX = 0.60 * instVelocityX + 0.40 * readerRootContainer.kbdVelocityX;
            }

            if (readerPage.isZoomedPanActive()) {
                // Single-finger 2D pan across zoomed PDF/CBZ page without flipping chapters
                if (Math.abs(stepX) >= 0.5 || Math.abs(stepY) >= 0.5) {
                    readerPage.panZoomedByKeyboardDelta(stepX, stepY);
                }
            } else if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                // Swiping UP (stepY < 0) advances DOWN into content (scrollDelta > 0)
                // Swiping DOWN (stepY > 0) scrolls UP into earlier content (scrollDelta < 0)
                var mult = (bookManager.isPdf && !bookManager.isPdfReflow) ? 1.15 : 0.35;
                var scrollDelta = -stepY * mult;
                if (Math.abs(scrollDelta) >= 0.5) {
                    scrollByDelta(scrollDelta);
                }
            } else {
                // Paged mode (EPUB / TXT / FB2 / Reflow)
                // Passport touchkeyboard: giảm nhạy dọc, vuốt ngang 70% chiều rộng bàn phím mới sang trang
                readerRootContainer.kbdTouchAccumY += stepY;
                readerRootContainer.kbdTouchAccumX += stepX;

                var kbdW = (typeof bookManager !== "undefined" && bookManager.screenWidth > 0) ? bookManager.screenWidth : 1440;
                var horizReq = 0.25 * kbdW;
                var totalDeltaX = curX - readerRootContainer.kbdTouchStartX;

                if (!readerRootContainer.kbdPageTurnedInGesture && (now - readerRootContainer.lastPageTurnTime > 260)) {
                    var rtl = isMangaRtlPaged();
                    // Ngang: vuốt nhẹ 25% chiều rộng bàn phím để sang trang mượt mà
                    if (totalDeltaX <= -horizReq || readerRootContainer.kbdTouchAccumX <= -horizReq) {
                        if (rtl) turnPrev(); else turnNext();
                        readerRootContainer.lastPageTurnTime = now;
                        readerRootContainer.kbdPageTurnedInGesture = true;
                    } else if (totalDeltaX >= horizReq || readerRootContainer.kbdTouchAccumX >= horizReq) {
                        if (rtl) turnNext(); else turnPrev();
                        readerRootContainer.lastPageTurnTime = now;
                        readerRootContainer.kbdPageTurnedInGesture = true;
                    // Dọc: giảm nhạy (phải vuốt dứt khoát >= 220px)
                    } else if (readerRootContainer.kbdTouchAccumY < -220) {
                        turnNext();
                        readerRootContainer.lastPageTurnTime = now;
                        readerRootContainer.kbdPageTurnedInGesture = true;
                    } else if (readerRootContainer.kbdTouchAccumY > 220) {
                        turnPrev();
                        readerRootContainer.lastPageTurnTime = now;
                        readerRootContainer.kbdPageTurnedInGesture = true;
                    }
                }
            }
        } else if (t === 2 || t === 3) {
            if (fid === readerRootContainer.kbdF0Id) {
                readerRootContainer.kbdF0Id = -1;
            } else if (fid === readerRootContainer.kbdF1Id) {
                readerRootContainer.kbdF1Id = -1;
            } else {
                readerRootContainer.kbdF0Id = -1;
                readerRootContainer.kbdF1Id = -1;
            }

            if (readerRootContainer.kbdPinchConfirmed) {
                readerRootContainer.kbdPinchCooldownUntil = now + 180;
                readerRootContainer.kbdTouchLastY = 0;
                readerRootContainer.kbdTouchLastX = 0;
                readerRootContainer.kbdTouchAccumY = 0;
                readerRootContainer.kbdTouchAccumX = 0;
                readerRootContainer.kbdPageTurnedInGesture = false;
                if (readerRootContainer.kbdF0Id === -1 && readerRootContainer.kbdF1Id === -1) {
                    readerRootContainer.kbdPinchConfirmed = false;
                    readerRootContainer.kbdPrimaryId = -1;
                    readerRootContainer.kbdPinchStartDist = 0;
                    readerRootContainer.kbdPinchCenterX = 0;
                    readerRootContainer.kbdPinchCenterY = 0;
                }
                return;
            }

            // Seamless thumb-handoff if alternating fingers ("one up, one down") without pinching
            var remId = (readerRootContainer.kbdF0Id !== -1) ? readerRootContainer.kbdF0Id : readerRootContainer.kbdF1Id;
            if (remId !== -1) {
                if (fid === readerRootContainer.kbdPrimaryId) {
                    var remX = (remId === readerRootContainer.kbdF0Id) ? readerRootContainer.kbdF0X : readerRootContainer.kbdF1X;
                    var remY = (remId === readerRootContainer.kbdF0Id) ? readerRootContainer.kbdF0Y : readerRootContainer.kbdF1Y;
                    readerRootContainer.kbdPrimaryId = remId;
                    readerRootContainer.kbdTouchStartX = remX;
                    readerRootContainer.kbdTouchStartY = remY;
                    readerRootContainer.kbdTouchLastX = remX;
                    readerRootContainer.kbdTouchLastY = remY;
                    readerRootContainer.kbdTouchAccumX = 0;
                    readerRootContainer.kbdTouchAccumY = 0;
                    readerRootContainer.kbdVelocityX = 0;
                    readerRootContainer.kbdVelocityY = 0;
                    readerRootContainer.kbdPageTurnedInGesture = false;
                }
                return;
            }

            readerRootContainer.kbdPrimaryId = -1;
            readerRootContainer.kbdTouchLastY = 0;
            readerRootContainer.kbdTouchLastX = 0;
            readerRootContainer.kbdTouchAccumY = 0;
            readerRootContainer.kbdTouchAccumX = 0;
            readerRootContainer.kbdPageTurnedInGesture = false;

            // Start kinetic inertia coasting if flicked with velocity (zoomed 2D pan or vertical scroll)
            if (readerPage.isZoomedPanActive()) {
                if (Math.abs(readerRootContainer.kbdVelocityX) > 0.18 || Math.abs(readerRootContainer.kbdVelocityY) > 0.18) {
                    inertiaTimer.start();
                }
            } else if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                var minVel = (bookManager.isPdf && !bookManager.isPdfReflow) ? 0.15 : 0.25;
                if (Math.abs(readerRootContainer.kbdVelocityY) > minVel) {
                    inertiaTimer.start();
                }
            }
        }
    }

    function handleTrackpad(event) {
        var now = new Date().getTime();
        // If capacitive touch keyboard on Passport is active, defer to it
        if (now - readerRootContainer.lastKbdTouchTime < 300) {
            return;
        }

        var isM = event.isMove();
        var dy = event.deltaY;
        var dx = event.deltaX;

        // Deduplicate bubbled event from child controls in same tick (< 20ms)
        if (readerRootContainer.lastTrackpadDy === dy &&
            readerRootContainer.lastTrackpadDx === dx &&
            readerRootContainer.lastTrackpadIsMove === isM &&
            (now - readerRootContainer.lastTrackpadTime < 20)) {
            return;
        }
        readerRootContainer.lastTrackpadDy = dy;
        readerRootContainer.lastTrackpadDx = dx;
        readerRootContainer.lastTrackpadIsMove = isM;
        readerRootContainer.lastTrackpadTime = now;

        // When inline search overlay is open, Q20 trackpad swipes up/down through results
        if (readerPage.searchOverlayOpen) {
            if (isM) {
                readerRootContainer.tpSearchAccumY += dy;
                if (readerRootContainer.tpSearchAccumY >= 14) {
                    readerRootContainer.tpSearchAccumY = 0;
                    readerRootContainer.lastSearchNavTime = now;
                    readerPage.searchMoveSelection(+1);
                } else if (readerRootContainer.tpSearchAccumY <= -14) {
                    readerRootContainer.tpSearchAccumY = 0;
                    readerRootContainer.lastSearchNavTime = now;
                    readerPage.searchMoveSelection(-1);
                }
            } else if (event.isEnd()) {
                readerRootContainer.tpSearchAccumY = 0;
            } else if (event.isPressed()) {
                if (overlaySearchField.focused) {
                    readerRootContainer.requestFocus();
                } else {
                    readerPage.searchMoveSelection(+1);
                }
            }
            return;
        }

        if (isM) {
            if (readerPage.isZoomedPanActive()) {
                readerPage.panZoomedByKeyboardDelta(-dx * 2.5, -dy * 2.5);
            } else if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                // Swiping UP on Passport/Classic keyboard has deltaY < 0.
                // In reading, swiping UP advances DOWN into content (positive scrollDelta).
                var scrollDelta = -dy * 2.0;
                if (Math.abs(scrollDelta) >= 0.8) {
                    accumulateScroll(scrollDelta);
                }
            } else {
                // Paged mode (EPUB / TXT / FB2 / PDF Reflow)
                readerRootContainer.tpAccumY += dy;
                readerRootContainer.tpAccumX += dx;

                // Calibrated threshold for Classic trackpad navigation
                if (!readerRootContainer.tpPageTurned && (now - readerRootContainer.lastPageTurnTime > 260)) {
                    var rtlTp = isMangaRtlPaged();
                    var tpNextX = rtlTp ? (readerRootContainer.tpAccumX > 18) : (readerRootContainer.tpAccumX < -18);
                    var tpPrevX = rtlTp ? (readerRootContainer.tpAccumX < -18) : (readerRootContainer.tpAccumX > 18);
                    // Swiping UP (dy < 0) or forward horizontal = Next page
                    if (readerRootContainer.tpAccumY < -15 || tpNextX) {
                        turnNext();
                        readerRootContainer.lastPageTurnTime = now;
                        readerRootContainer.tpAccumY = 0;
                        readerRootContainer.tpAccumX = 0;
                        readerRootContainer.tpPageTurned = true;
                    // Swiping DOWN (dy > 0) or backward horizontal = Prev page
                    } else if (readerRootContainer.tpAccumY > 15 || tpPrevX) {
                        turnPrev();
                        readerRootContainer.lastPageTurnTime = now;
                        readerRootContainer.tpAccumY = 0;
                        readerRootContainer.tpAccumX = 0;
                        readerRootContainer.tpPageTurned = true;
                    }
                }
            }
        } else if (event.isEnd()) {
            readerRootContainer.tpAccumY = 0;
            readerRootContainer.tpAccumX = 0;
            readerRootContainer.tpPageTurned = false;
            flushPendingScroll();
        } else if (event.isPressed()) {
            if (!(bookManager.isPdf && !bookManager.isPdfReflow)) {
                turnNext();
            }
        }
    }

    function handleNavigation(event) {
        var now = new Date().getTime();
        var t = event.navigationEventType;

        if (readerPage.searchOverlayOpen) {
            if (t === 4) {
                readerPage.closeSearchOverlay();
                return;
            }
            if (now - readerRootContainer.lastTrackpadTime < 150) {
                return;
            }
            if ((t === 2 || t === 3) && (now - readerRootContainer.lastSearchNavTime >= 110)) {
                readerRootContainer.lastSearchNavTime = now;
                readerPage.searchMoveSelection(t === 3 ? +1 : -1);
            }
            return;
        }

        // Ignore OS-synthesized navigation duplicates when touch keyboard or trackpad already handled input
        if (t !== 4 && ((now - readerRootContainer.lastTrackpadTime < 150) || (now - readerRootContainer.lastKbdTouchTime < 350))) {
            return;
        }

        var mult = event.multiplier > 0 ? event.multiplier : 1;

        // NavigationEventType: Left = 0, Right = 1, Up = 2, Down = 3, Cancel = 4
        if (t === 4) {
            if (pdfScrollView.selectModeActive) {
                pdfScrollView.exitDirectSelect();
            } else if (readerPage.showShortcutsHelp) {
                readerPage.showShortcutsHelp = false;
            } else if (footnoteOverlayContainer.visible) {
                footnoteOverlayContainer.visible = false;
            } else if (readerPage.showLayoutPopup || readerPage.showFontPopup || readerPage.showThemePopup || readerPage.showDisplayHud) {
                readerPage.showLayoutPopup = false;
                readerPage.showFontPopup = false;
                readerPage.showThemePopup = false;
                readerPage.showDisplayHud = false;
            } else {
                dismissOpeningBook();
            }
            return;
        }
        if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
            // Up = scroll forward/down (+); Down = scroll backward/up (-)
            if (t === 2) {
                accumulateScroll(75 * mult);
            } else if (t === 3) {
                accumulateScroll(-75 * mult);
            }
        } else {
            var rtlNav = isMangaRtlPaged();
            var navNext = (t === 2) || (rtlNav ? (t === 1) : (t === 0));
            var navPrev = (t === 3) || (rtlNav ? (t === 0) : (t === 1));
            if (navNext) {
                turnNext();
            } else if (navPrev) {
                turnPrev();
            }
        }
    }

    function handleHardwareKey(event) {
        var k = event.key;
        var u = ("" + event.unicode).toLowerCase();

        if (readerPage.searchOverlayOpen) {
            if (k === 61271 || k === 61481 || k === 61273 || k === 61483) {
                readerPage.searchMoveSelection(+1);
                return;
            }
            if (k === 61270 || k === 61480 || k === 61272 || k === 61482) {
                readerPage.searchMoveSelection(-1);
                return;
            }
            if (overlaySearchField.focused) {
                return;
            }
            if (k === 27 || u === "f" || k === 70 || k === 102) {
                readerPage.closeSearchOverlay();
            }
            return;
        }

        if (k === 27 && pdfScrollView.selectModeActive) {
            pdfScrollView.exitDirectSelect();
            return;
        }

        // 1. Space or Shift+Space (supports TTS play/pause)
        if (k === 32 || u === " ") {
            if (ttsManager.active) {
                ttsManager.togglePlayPause();
            } else if (event.shiftPressed) {
                turnPrev();
            } else if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                scrollLineDown();
            } else {
                turnNext();
            }
            return;
        }

        // 2. Left / Right arrows (respect Manga RTL direction)
        var isRightArrow = (k === 61269 || k === 61479);
        var isLeftArrow = (k === 61268 || k === 61478);
        if (isRightArrow || isLeftArrow) {
            if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                if (isRightArrow) scrollLineDown(); else scrollLineUp();
            } else {
                var rtlKey = isMangaRtlPaged();
                var goNextKey = rtlKey ? isLeftArrow : isRightArrow;
                if (goNextKey) turnNext(); else turnPrev();
            }
            return;
        }

        // 3. Hardware PageDown / Down arrow
        if (k === 61271 || k === 61481 || k === 61273 || k === 61483) {
            if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                scrollLineDown();
            } else {
                turnNext();
            }
            return;
        }

        // 4. Hardware PageUp / Up arrow / Backspace
        if (k === 8 || k === 61270 || k === 61480 || k === 61272 || k === 61482) {
            if (bookManager.readingMode === "scroll" || (bookManager.isPdf && !bookManager.isPdfReflow)) {
                scrollLineUp();
            } else {
                turnPrev();
            }
            return;
        }

        // 4. Return / Enter: Toggle Fullscreen
        if (k === 13 || k === 61453 || u === "\r" || u === "\n") {
            toggleFullscreen();
            return;
        }

        // 5. N: Next Chapter
        if (u === "n" || k === 78 || k === 110) {
            bookManager.nextChapter();
            return;
        }

        // 6. P: Prev Chapter
        if (u === "p" || k === 80 || k === 112) {
            bookManager.prevChapter();
            return;
        }

        // 7. T: Jump to Top (First Chapter / Page 1)
        if (u === "t" || k === 84 || k === 116) {
            if (bookManager.isPdf && !bookManager.isPdfReflow) {
                bookManager.goToChapter(1);
            } else if (bookManager.readingMode === "paged") {
                webView.evaluateJavaScript("if (typeof goToPage === 'function') goToPage(1);");
            } else {
                webView.evaluateJavaScript("var vp = document.getElementById('reader-viewport'); if (vp) { vp.scrollTop = 0; updatePageInfo(); }");
            }
            return;
        }

        // 8. B: Jump to Bottom (Last Chapter / Last Page)
        if (u === "b" || k === 66 || k === 98) {
            if (bookManager.isPdf && !bookManager.isPdfReflow) {
                bookManager.goToChapter(bookManager.totalChapters);
            } else if (bookManager.readingMode === "paged") {
                webView.evaluateJavaScript("if (typeof goToPage === 'function' && typeof totalPages !== 'undefined') goToPage(totalPages);");
            } else {
                webView.evaluateJavaScript("var vp = document.getElementById('reader-viewport'); if (vp) { vp.scrollTop = vp.scrollHeight; updatePageInfo(); }");
            }
            return;
        }

        // 9. U: Jump back to previous reading position
        if (u === "u" || k === 85 || k === 117) {
            jumpBack();
            return;
        }

        // 10. M: Toggle Bookmark at current position
        if (u === "m" || k === 77 || k === 109) {
            var isBmAdded = bookManager.toggleBookmarkCurrentPosition();
            readerToast.body = isBmAdded ? (qsTr("Đã đánh dấu trang: ") + bookManager.currentChapterTitle) : (qsTr("Đã bỏ dấu trang"));
            readerToast.show();
            return;
        }

        // 11. H: Open Highlights & Bookmarks sheet
        if (u === "h" || k === 72 || k === 104) {
            readerPage.getHighlightSheet().open();
            return;
        }

        // 12. F: Open Inline Search Overlay
        if (u === "f" || k === 70 || k === 102) {
            readerPage.openSearchOverlay("");
            return;
        }

        // 13. D: Cycle Reading Theme (Dark -> Sepia -> Light -> Dark, or invert on Raster PDF)
        if (u === "d" || k === 68 || k === 100) {
            readerPage.toggleTheme();
            if (bookManager.isPdf && !bookManager.isPdfReflow) {
                readerToast.body = bookManager.pdfInverted ? qsTr("Giao diện: Tối (AMOLED)") : qsTr("Giao diện: Sáng");
            } else {
                var curT = bookManager.theme;
                readerToast.body = curT === "dark" ? qsTr("Giao diện: Tối (AMOLED)") :
                                  (curT === "sepia" ? qsTr("Giao diện: Vàng dịu (Sepia)") : qsTr("Giao diện: Sáng"));
            }
            readerToast.show();
            return;
        }

        // 14. A: Toggle Text-to-Speech (TTS)
        if (u === "a" || k === 65 || k === 97) {
            if (bookManager.currentFormat !== "cbz") {
                bookManager.toggleTts();
            }
            return;
        }

        // 15. Z: Increase font size
        if (u === "z" || k === 90 || k === 122) {
            var newFsUp = Math.min(36, bookManager.fontSize + 1);
            bookManager.setFontSize(newFsUp);
            readerToast.body = qsTr("Cỡ chữ: ") + newFsUp + " px";
            readerToast.show();
            return;
        }

        // 16. X: Decrease font size (adjacent to Z under left thumb)
        if (u === "x" || k === 88 || k === 120) {
            var newFsDown = Math.max(10, bookManager.fontSize - 1);
            bookManager.setFontSize(newFsDown);
            readerToast.body = qsTr("Cỡ chữ: ") + newFsDown + " px";
            readerToast.show();
            return;
        }

        // 17. G: Open Table of Contents (TOC)
        if (u === "g" || k === 71 || k === 103) {
            readerPage.getTocSheet().open();
            return;
        }

        // 18. L: Open Dictionary
        if (u === "l" || k === 76 || k === 108) {
            readerPage.getDictSheet().open();
            return;
        }

        // 19. O (or ?): Toggle Keyboard Shortcuts Help Overlay
        if (u === "o" || u === "?" || k === 79 || k === 111) {
            readerPage.showShortcutsHelp = !readerPage.showShortcutsHelp;
            return;
        }
    }

    function handleThemeChanged() { applyStyleLive(); }
    function handleFontSizeChanged() { applyStyleLive(); }
    function handleFontFamilyChanged() { applyStyleLive(); }
    function handleMarginsChanged() { applyStyleLive(); }
    function handleLineSpacingChanged() { applyStyleLive(); }
    function handleEyeRestReminder() {
        readerToast.body = qsTr("Bạn đã đọc liên tục một chặng — hãy nghỉ mắt 20 giây nhé!") + Retranslate.onLanguageChanged;
        readerToast.show();
    }

    function handlePageRenderTimeout() {
        readerPage.isRendering = false;
        bookManager.setIsLoadingBook(false);
    }

    function handleRequestScrollToAnchor(anchor) {
        if (anchor && anchor !== "") {
            webView.evaluateJavaScript("if (typeof scrollToAnchor === 'function') scrollToAnchor(" + JSON.stringify(anchor) + ");");
        }
    }

    function handleRequestScrollToHighlight(highlightId) {
        if (highlightId && highlightId !== "" && webView.loadProgress >= 100) {
            bookManager.consumePendingHighlightId();
            webView.evaluateJavaScript("if (typeof scrollToHighlight === 'function') scrollToHighlight(" + JSON.stringify(highlightId) + ");");
        }
    }

    function handleShowFootnotePopup(fnTitle, fnBody) {
        if (fnBody && fnBody !== "") {
            footnoteOverlayContainer.footnoteTitle = (fnTitle && fnTitle !== "") ? fnTitle : qsTr("Chú thích");
            footnoteOverlayContainer.footnoteBody = fnBody;
            footnoteOverlayContainer.visible = true;
        }
    }

    function handleCurrentChapterChanged() {
        initialHtmlLoadTimer.stop();
        if (footnoteOverlayContainer.visible) {
            footnoteOverlayContainer.visible = false;
        }
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            readerPage.isRendering = true;
            bookManager.startWatchdog(1200);
            readerPage._htmlLoadT0 = Date.now();
            webView.html = bookManager.currentContent;
        }
    }

    function handleReadingModeChanged() {
        if (bookManager.readingMode !== "scroll" && readerPage.autoScrollActive) {
            readerPage.autoScrollActive = false;
            autoScrollTimer.stop();
        }
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            readerPage.isRendering = true;
            bookManager.startWatchdog(1200);
            readerPage._htmlLoadT0 = Date.now();
            webView.html = bookManager.currentContent;
        }
    }

    function handleCurrentPdfImageChanged() {
        readerPage.isRendering = false;
        bookManager.stopWatchdog();
        bookManager.setIsLoadingBook(false);
    }

    function handlePdfOpenError(message) {
        readerPage.isRendering = false;
        bookManager.stopWatchdog();
        bookManager.setIsLoadingBook(false);
        if (message && message !== "") {
            readerToast.body = message;
            readerToast.show();
        }
    }

    function handleTtsCurrentSentenceChanged(index, text) {
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            webView.evaluateJavaScript("if (typeof highlightTtsSentence === 'function') highlightTtsSentence(" + JSON.stringify(text) + ");");
        } else if (readerPage._pdfOcrTextSheet && readerPage._pdfOcrTextSheet.isOpen) {
            if (readerPage._pdfOcrTextSheet.pageNumber !== bookManager.currentChapterIndex) {
                readerPage._pdfOcrTextSheet.openForPage(bookManager.currentChapterIndex);
            } else {
                readerPage._pdfOcrTextSheet.syncTtsSentence(text);
            }
        }
    }

    function handleTtsActiveChanged(active) {
        if (active) {
            readerPage.autoScrollActive = false;
            autoScrollTimer.stop();
        } else {
            webView.evaluateJavaScript("if (typeof clearTtsHighlight === 'function') clearTtsHighlight();");
        }
    }

    function handleTtsErrorOccurred(message) {
        if (message && message !== "") {
            ttsToast.body = message;
            ttsToast.show();
        }
    }

    function openSearchOverlay(initialQuery) {
        readerPage.searchOverlayOpen = true;
        readerRootContainer.kbdSearchAccumY = 0;
        readerRootContainer.tpSearchAccumY = 0;
        if (initialQuery && initialQuery.length > 0) {
            overlaySearchDebounceTimer.stop();
            overlaySearchField.text = initialQuery;
            executeOverlaySearch();
        } else if (overlaySearchField.text.trim().length > 0 && overlayResultsModel.size() > 0) {
            var idx = Math.max(0, Math.min(overlayResultsModel.size() - 1, readerPage.selectedSearchResultIdx));
            selectOverlayResult(idx);
        }
        overlaySearchField.requestFocus();
    }

    function closeSearchOverlay() {
        overlaySearchDebounceTimer.stop();
        readerPage.searchOverlayOpen = false;
        readerRootContainer.kbdSearchAccumY = 0;
        readerRootContainer.tpSearchAccumY = 0;
        clearOverlayHighlights();
        readerRootContainer.requestFocus();
    }

    function clearOverlayHighlights() {
        readerPage.pendingSearchQuery = "";
        readerPage.pendingSearchMatchIndex = -1;
        readerPage.inPageCurrent = 0;
        readerPage.inPageTotal = 0;
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            webView.evaluateJavaScript("window._librisLastSearchTerm='';if(typeof clearInPageSearch==='function')clearInPageSearch();");
        } else {
            pdfScrollView.pdfHighlightSearchQuery = "";
            pdfScrollView.refreshPdfHighlights();
        }
    }

    function executeOverlaySearch() {
        var q = overlaySearchField.text.trim();
        readerPage.activeOverlaySearchTerm = q;
        if (q.length === 0) {
            overlayResultsModel.clear();
            readerPage.selectedSearchResultIdx = -1;
            clearOverlayHighlights();
            return;
        }
        bookManager.searchBook(q, "full");
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            var escQ = JSON.stringify(q);
            webView.evaluateJavaScript("window._librisLastSearchTerm=" + escQ + ";if(typeof searchInPage==='function'){searchInPage(" + escQ + ",false);}");
        }
    }

    function handleSearchResultsUpdated() {
        if (!readerPage.searchOverlayOpen) return;
        overlayResultsModel.clear();
        var raw = bookManager.searchResults;
        var count = raw ? raw.length : 0;
        if (count === 0) {
            readerPage.selectedSearchResultIdx = -1;
            clearOverlayHighlights();
            return;
        }
        var mapped = [];
        var defaultIdx = 0;
        var foundCurrentChapter = false;
        var pagePrefix = qsTr("Trang ");
        for (var i = 0; i < count; ++i) {
            var r = raw[i];
            var pgDisp = "";
            if (r.approxPage && r.approxPage > 0) {
                pgDisp = (r.approxTotalPages && r.approxTotalPages > 1)
                    ? (pagePrefix + "~" + r.approxPage + "/" + r.approxTotalPages)
                    : (pagePrefix + r.approxPage);
            }
            var item = {
                chapterIndex: r.chapterIndex,
                matchIndex: r.matchIndex,
                matchNum: r.matchNum,
                chapterTitle: r.chapterTitle,
                pageDisplay: pgDisp,
                snippet: r.snippet,
                matchWord: r.matchWord,
                isSelected: false,
                rowDisplayNum: i + 1
            };
            mapped.push(item);
            if (!foundCurrentChapter && r.chapterIndex === bookManager.currentChapterIndex) {
                defaultIdx = i;
                foundCurrentChapter = true;
            }
        }
        overlayResultsModel.append(mapped);
        readerPage.selectedSearchResultIdx = -1;
        selectOverlayResult(defaultIdx);
    }

    function searchMoveSelection(delta) {
        var total = overlayResultsModel.size();
        if (total <= 0) return;
        var cur = readerPage.selectedSearchResultIdx;
        var next = (cur < 0) ? 0 : ((cur + delta + total) % total);
        selectOverlayResult(next);
    }

    function selectOverlayResult(idx) {
        var total = overlayResultsModel.size();
        if (idx < 0 || idx >= total) return;
        var prev = readerPage.selectedSearchResultIdx;
        if (prev >= 0 && prev < total && prev !== idx) {
            var oldItem = overlayResultsModel.value(prev);
            if (oldItem) {
                oldItem.isSelected = false;
                overlayResultsModel.replace(prev, oldItem);
            }
        }
        var newItem = overlayResultsModel.value(idx);
        if (!newItem) return;
        if (!newItem.isSelected) {
            newItem.isSelected = true;
            overlayResultsModel.replace(idx, newItem);
        }
        readerPage.selectedSearchResultIdx = idx;
        overlayResultsList.scrollToItem([idx], ScrollAnimation.Smooth);
        activateSearchResultHighlight(newItem);
    }

    function activateSearchResultHighlight(item) {
        if (!item) return;
        var q = readerPage.activeOverlaySearchTerm;
        if (!q || q.length === 0) return;
        var mIdx = (typeof item.matchIndex !== "undefined" && item.matchIndex !== null) ? item.matchIndex : 0;

        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            pdfScrollView.pdfHighlightSearchQuery = q;
            pdfScrollView.jumpToPage(item.chapterIndex);
            pdfScrollView.refreshPdfHighlights();
            return;
        }
        if (item.chapterIndex !== bookManager.currentChapterIndex) {
            readerPage.pushJumpHistory();
            readerPage.pendingSearchQuery = q;
            readerPage.pendingSearchMatchIndex = mIdx;
            bookManager.goToChapter(item.chapterIndex);
        } else {
            var escQ = JSON.stringify(q);
            webView.evaluateJavaScript(
                "if (typeof totalMatches === 'undefined' || totalMatches === 0 || window._librisLastSearchTerm !== " + escQ + ") {" +
                "  window._librisLastSearchTerm = " + escQ + ";" +
                "  if (typeof searchInPage === 'function') searchInPage(" + escQ + ", false);" +
                "}" +
                "if (typeof jumpToMatch === 'function') jumpToMatch(" + mIdx + ");"
            );
        }
    }

    function cleanup() {
        if (overlaySearchDebounceTimer) {
            overlaySearchDebounceTimer.stop();
        }
        if (pdfTapTimer) {
            pdfTapTimer.stop();
        }
        if (pdfScrollSettleTimer) {
            pdfScrollSettleTimer.stop();
        }
        if (pdfJumpSyncGuardTimer) {
            pdfJumpSyncGuardTimer.stop();
        }
        if (pdfKbdScrollFlushTimer) {
            pdfKbdScrollFlushTimer.stop();
        }
        if (inertiaTimer) {
            inertiaTimer.stop();
        }
        if (initialFocusTimer) {
            initialFocusTimer.stop();
        }
        if (initialHtmlLoadTimer) {
            initialHtmlLoadTimer.stop();
        }
        readerPage.autoScrollActive = false;
        if (autoScrollTimer) {
            autoScrollTimer.stop();
        }
        if (footnoteOverlayContainer.visible) {
            footnoteOverlayContainer.visible = false;
        }
        if (readerPage._activated) {
            readerPage._activated = false;
            try {
                if (typeof bookManager !== "undefined" && bookManager) {
                    bookManager.themeChanged.disconnect(readerPage.handleThemeChanged);
                    bookManager.focusModeChanged.disconnect(readerPage.handleFocusModeChanged);
                    bookManager.fontSizeChanged.disconnect(readerPage.handleFontSizeChanged);
                    bookManager.fontFamilyChanged.disconnect(readerPage.handleFontFamilyChanged);
                    bookManager.marginsChanged.disconnect(readerPage.handleMarginsChanged);
                    bookManager.lineSpacingChanged.disconnect(readerPage.handleLineSpacingChanged);
                    bookManager.textAlignChanged.disconnect(readerPage.handleLineSpacingChanged);
                    bookManager.typographyChanged.disconnect(readerPage.handleLineSpacingChanged);
                    bookManager.eyeRestReminder.disconnect(readerPage.handleEyeRestReminder);
                    bookManager.overridePublisherCssChanged.disconnect(readerPage.handleCurrentChapterChanged);
                    bookManager.pageRenderTimeout.disconnect(readerPage.handlePageRenderTimeout);
                    bookManager.requestScrollToAnchor.disconnect(readerPage.handleRequestScrollToAnchor);
                    bookManager.requestScrollToHighlight.disconnect(readerPage.handleRequestScrollToHighlight);
                    bookManager.showFootnotePopup.disconnect(readerPage.handleShowFootnotePopup);
                    bookManager.currentChapterChanged.disconnect(readerPage.handleCurrentChapterChanged);
                    bookManager.readingModeChanged.disconnect(readerPage.handleReadingModeChanged);
                    bookManager.columnLayoutChanged.disconnect(readerPage.handleReadingModeChanged);
                    bookManager.tapZoneModeChanged.disconnect(readerPage.handleTapZoneChanged);
                    bookManager.tapToTurnEnabledChanged.disconnect(readerPage.handleTapZoneChanged);
                    bookManager.currentPdfImageChanged.disconnect(readerPage.handleCurrentPdfImageChanged);
                    bookManager.pdfJumpToPageRequested.disconnect(readerPage.handlePdfJumpToPageRequested);
                    bookManager.pdfOpenError.disconnect(readerPage.handlePdfOpenError);
                    bookManager.isPdfReflowChanged.disconnect(readerPage.rebuildOverflowActions);
                    bookManager.hasPdfTextChanged.disconnect(readerPage.rebuildOverflowActions);
                    bookManager.currentBookChanged.disconnect(readerPage.rebuildOverflowActions);
                    bookManager.currentBookChanged.disconnect(pdfScrollView.handleBookReloaded);
                    if (bookManager.pdfPagesModel) {
                        bookManager.pdfPagesModel.itemUpdated.disconnect(pdfScrollView.handleModelItemUpdated);
                    }
                    bookManager.readingModeChanged.disconnect(readerPage.rebuildOverflowActions);
                    bookManager.pagePositionChanged.disconnect(readerPage.syncScrubberFromBookManager);
                    bookManager.volumePageNextRequested.disconnect(readerPage.turnNext);
                    bookManager.volumePagePrevRequested.disconnect(readerPage.turnPrev);
                    bookManager.searchResultsChanged.disconnect(readerPage.handleSearchResultsUpdated);
                    bookManager.highlightsChanged.disconnect(pdfScrollView.refreshPdfHighlights);
                    bookManager.pdfOcrCompleted.disconnect(pdfScrollView.handlePdfOcrCompleted);
                }
            } catch (e) {}
            try {
                if (typeof ttsManager !== "undefined" && ttsManager) {
                    ttsManager.currentSentenceChanged.disconnect(readerPage.handleTtsCurrentSentenceChanged);
                    ttsManager.activeChanged.disconnect(readerPage.handleTtsActiveChanged);
                    ttsManager.errorOccurred.disconnect(readerPage.handleTtsErrorOccurred);
                }
            } catch (e) {}
            try {
                if (typeof bookManager !== "undefined" && bookManager) {
                    bookManager.customFontsChanged.disconnect(readerPage.markFontListDirty);
                    bookManager.languageChanged.disconnect(readerPage.markFontListDirty);
                    bookManager.languageChanged.disconnect(readerPage.rebuildOverflowActions);
                    bookManager.screenSizeChanged.disconnect(readerPage.handleScreenSizeChanged);
                }
            } catch (e) {}
        }
        try {
            if (readerPage._dictSheet && typeof readerPage._dictSheet.cleanup === "function") {
                readerPage._dictSheet.cleanup();
            }
        } catch (e) {}
        try {
            if (readerPage._highlightSheet && typeof readerPage._highlightSheet.cleanup === "function") {
                readerPage._highlightSheet.cleanup();
            }
        } catch (e) {}
        try {
            if (readerPage._tocSheet && typeof readerPage._tocSheet.cleanup === "function") {
                readerPage._tocSheet.cleanup();
            }
        } catch (e) {}
        try {
            if (readerPage._pdfOcrTextSheet && typeof readerPage._pdfOcrTextSheet.cleanup === "function") {
                readerPage._pdfOcrTextSheet.cleanup();
            }
        } catch (e) {}
        try {
            if (readerPage.activeSettingsSheet) {
                if (typeof readerPage.activeSettingsSheet.cleanup === "function") {
                    readerPage.activeSettingsSheet.cleanup();
                }
                readerPage.activeSettingsSheet.destroy();
                readerPage.activeSettingsSheet = null;
            }
        } catch (e) {}
    }

    function handleScreenSizeChanged() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            pdfScrollView.pageWidth = (bookManager.screenWidth > 0) ? bookManager.screenWidth : 720;
            pdfScrollView.rebuildLayout();
            pdfScrollView.jumpToPage(Math.max(1, bookManager.currentChapterIndex));
        } else {
            webView.preferredWidth = (bookManager.screenWidth > 0) ? bookManager.screenWidth : 720;
            webView.evaluateJavaScript("if (window.updatePageInfo) { window.updatePageInfo(); if (window.readingMode === 'paged' && window.goToPage && typeof curPage === 'number') { window.goToPage(curPage); } }");
        }
    }

    function handleTapZoneChanged() {
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            webView.evaluateJavaScript("window.tapZoneMode='" + bookManager.tapZoneMode + "';window.tapToTurnEnabled=" + (bookManager.tapToTurnEnabled ? "true" : "false") + ";");
        }
    }

    function handleFocusModeChanged() {
        if (!bookManager.isPdf || bookManager.isPdfReflow) {
            webView.evaluateJavaScript("if (window.setLibrisFocusMode) window.setLibrisFocusMode(" + (bookManager.focusModeEnabled ? "true" : "false") + ");");
        }
    }

    function activateForBook() {
        if (readerPage._activated) return;
        readerPage._activated = true;
        bookManager.setIsReaderActive(true);
        app.disableFocusHighlight(readerRootContainer);
        app.disableFocusHighlight(pdfScrollView);
        initFocus();
        bookManager.setIsLoadingBook(false);
        if (bookManager.isPdf) {
            if (bookManager.currentPdfImage) {
                readerPage.isRendering = false;
            } else {
                bookManager.startWatchdog(1200);
            }
        } else {
            readerPage.isRendering = true;
            bookManager.startWatchdog(1500);
            initialHtmlLoadTimer.start();
        }

        var bm = bookManager;
        var rp = readerPage;
        bm.themeChanged.connect(rp.handleThemeChanged);
        bm.focusModeChanged.connect(rp.handleFocusModeChanged);
        bm.fontSizeChanged.connect(rp.handleFontSizeChanged);
        bm.fontFamilyChanged.connect(rp.handleFontFamilyChanged);
        bm.marginsChanged.connect(rp.handleMarginsChanged);
        bm.lineSpacingChanged.connect(rp.handleLineSpacingChanged);
        bm.textAlignChanged.connect(rp.handleLineSpacingChanged);
        bm.typographyChanged.connect(rp.handleLineSpacingChanged);
        bm.eyeRestReminder.connect(rp.handleEyeRestReminder);
        bm.overridePublisherCssChanged.connect(rp.handleCurrentChapterChanged);
        bm.pageRenderTimeout.connect(rp.handlePageRenderTimeout);
        bm.requestScrollToAnchor.connect(rp.handleRequestScrollToAnchor);
        bm.requestScrollToHighlight.connect(rp.handleRequestScrollToHighlight);
        bm.showFootnotePopup.connect(rp.handleShowFootnotePopup);
        bm.currentChapterChanged.connect(rp.handleCurrentChapterChanged);
        bm.readingModeChanged.connect(rp.handleReadingModeChanged);
        bm.columnLayoutChanged.connect(rp.handleReadingModeChanged);
        bm.tapZoneModeChanged.connect(rp.handleTapZoneChanged);
        bm.tapToTurnEnabledChanged.connect(rp.handleTapZoneChanged);
        bm.currentPdfImageChanged.connect(rp.handleCurrentPdfImageChanged);
        bm.pdfJumpToPageRequested.connect(rp.handlePdfJumpToPageRequested);
        bm.pdfOpenError.connect(rp.handlePdfOpenError);
        bm.isPdfReflowChanged.connect(rp.rebuildOverflowActions);
        bm.hasPdfTextChanged.connect(rp.rebuildOverflowActions);
        bm.currentBookChanged.connect(rp.rebuildOverflowActions);
        bm.currentBookChanged.connect(pdfScrollView.handleBookReloaded);
        if (bm.pdfPagesModel) {
            bm.pdfPagesModel.itemUpdated.connect(pdfScrollView.handleModelItemUpdated);
        }
        bm.readingModeChanged.connect(rp.rebuildOverflowActions);
        bm.pagePositionChanged.connect(rp.syncScrubberFromBookManager);
        bm.volumePageNextRequested.connect(rp.turnNext);
        bm.volumePagePrevRequested.connect(rp.turnPrev);
        bm.searchResultsChanged.connect(rp.handleSearchResultsUpdated);
        bm.highlightsChanged.connect(pdfScrollView.refreshPdfHighlights);
        bm.pdfOcrCompleted.connect(pdfScrollView.handlePdfOcrCompleted);
        bm.customFontsChanged.connect(rp.markFontListDirty);
        bm.languageChanged.connect(rp.markFontListDirty);
        bm.languageChanged.connect(rp.rebuildOverflowActions);
        bm.screenSizeChanged.connect(rp.handleScreenSizeChanged);
        rp.syncScrubberFromBookManager();
        rp.rebuildOverflowActions();

        if (bookManager.isPdf && !bookManager.isPdfReflow && bookManager.totalChapters > 0) {
            pdfScrollView.jumpToPage(Math.max(1, bookManager.currentChapterIndex));
        }

        ttsManager.currentSentenceChanged.connect(rp.handleTtsCurrentSentenceChanged);
        ttsManager.activeChanged.connect(rp.handleTtsActiveChanged);
        ttsManager.errorOccurred.connect(rp.handleTtsErrorOccurred);
    }

    function rebuildOverflowActions() {
        var allOverflow = [
            pdfReflowAction, pdfSelectTextAction, pdfCropAction, pdfRotateAction, screenRotateAction, pdfInvertAction, pdfZoomToggleAction,
            mangaModeActionItem, highlightsAction, ttsAction, autoScrollAction,
            dictAction, focusModeActionItem, bionicAction, favActionItem, nextSeriesActionItem, infoAction
        ];
        for (var i = 0; i < allOverflow.length; ++i) {
            try {
                readerPage.removeAction(allOverflow[i]);
            } catch (e) {}
        }

        var fmt = (bookManager.currentFormat || "").toLowerCase();
        var isPdfGraphic = bookManager.isPdf && !bookManager.isPdfReflow;
        var isPdfReflowMode = bookManager.isPdf && bookManager.isPdfReflow;
        var isComic = (fmt === "cbz");
        var nb = bookManager.nextSeriesBook(bookManager.currentFilePath);
        var hasNextSeries = (nb && nb.filePath !== undefined && nb.filePath !== "");

        if (isPdfGraphic) {
            readerPage.addAction(pdfSelectTextAction, ActionBarPlacement.InOverflow);
            if (bookManager.pdfHasOcr || bookManager.hasPdfText) {
                readerPage.addAction(pdfReflowAction, ActionBarPlacement.InOverflow);
            }
            readerPage.addAction(ttsAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(pdfCropAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(pdfRotateAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(pdfInvertAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(pdfZoomToggleAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(dictAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(highlightsAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(favActionItem, ActionBarPlacement.InOverflow);
            readerPage.addAction(infoAction, ActionBarPlacement.InOverflow);
        } else if (isPdfReflowMode) {
            readerPage.addAction(pdfReflowAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(highlightsAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(ttsAction, ActionBarPlacement.InOverflow);
            if (bookManager.readingMode === "scroll") {
                readerPage.addAction(autoScrollAction, ActionBarPlacement.InOverflow);
            }
            readerPage.addAction(dictAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(focusModeActionItem, ActionBarPlacement.InOverflow);
            readerPage.addAction(favActionItem, ActionBarPlacement.InOverflow);
            readerPage.addAction(infoAction, ActionBarPlacement.InOverflow);
        } else if (isComic) {
            readerPage.addAction(mangaModeActionItem, ActionBarPlacement.InOverflow);
            readerPage.addAction(highlightsAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(favActionItem, ActionBarPlacement.InOverflow);
            if (hasNextSeries) {
                readerPage.addAction(nextSeriesActionItem, ActionBarPlacement.InOverflow);
            }
            readerPage.addAction(infoAction, ActionBarPlacement.InOverflow);
        } else {
            // Reflowable text formats: EPUB, MOBI/AZW3, FB2, TXT, Markdown, HTML
            readerPage.addAction(highlightsAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(ttsAction, ActionBarPlacement.InOverflow);
            if (bookManager.readingMode === "scroll") {
                readerPage.addAction(autoScrollAction, ActionBarPlacement.InOverflow);
            }
            readerPage.addAction(dictAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(focusModeActionItem, ActionBarPlacement.InOverflow);
            readerPage.addAction(bionicAction, ActionBarPlacement.InOverflow);
            readerPage.addAction(favActionItem, ActionBarPlacement.InOverflow);
            if (hasNextSeries) {
                readerPage.addAction(nextSeriesActionItem, ActionBarPlacement.InOverflow);
            }
            readerPage.addAction(infoAction, ActionBarPlacement.InOverflow);
        }
        if (!bookManager.isSquareScreen) {
            readerPage.addAction(screenRotateAction, ActionBarPlacement.InOverflow);
        }
        favActionItem.isBookFavorite = bookManager.isFavorite(bookManager.currentFilePath);
    }

    function handlePdfJumpToPageRequested(pageNumber) {
        pdfScrollView.jumpToPage(pageNumber);
    }

    function turnNext() {
        if (footnoteOverlayContainer.visible) {
            footnoteOverlayContainer.visible = false;
        }
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            bookManager.nextChapter();
        } else if (bookManager.readingMode === "paged") {
            webView.evaluateJavaScript("if (typeof nextPage === 'function') nextPage();");
        } else {
            webView.evaluateJavaScript("if (typeof pageDown === 'function') pageDown();");
        }
    }

    function turnPrev() {
        if (footnoteOverlayContainer.visible) {
            footnoteOverlayContainer.visible = false;
        }
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            bookManager.prevChapter();
        } else if (bookManager.readingMode === "paged") {
            webView.evaluateJavaScript("if (typeof prevPage === 'function') prevPage();");
        } else {
            webView.evaluateJavaScript("if (typeof pageUp === 'function') pageUp();");
        }
    }

    function isZoomedPanActive() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            return pdfScrollView.gpuZoomScale > 1.05;
        }
        if (bookManager.currentFormat === "cbz") {
            return readerPage.cbzZoomScale > 1.02;
        }
        return false;
    }

    function cbzHelperJs() {
        return "(function(){var c=window.__librisCbz||(window.__librisCbz={scale:1,panX:0,panY:0});" +
               "var vp=document.getElementById('reader-viewport')||document.body;" +
               "var imgs=document.querySelectorAll('.comic-img,img');if(!vp||!imgs.length)return null;" +
               "var img=imgs[0],vw=vp.clientWidth||window.innerWidth||720,vh=vp.clientHeight||window.innerHeight||720;" +
               "var bw=img.offsetWidth||img.naturalWidth||vw,bh=img.offsetHeight||img.naturalHeight||vh;" +
               "c.apply=function(){" +
               "var mx=Math.max(0,(bw*c.scale-vw)*0.5),my=Math.max(0,(bh*c.scale-vh)*0.5);" +
               "if(c.panX>mx)c.panX=mx;if(c.panX<-mx)c.panX=-mx;" +
               "if(c.panY>my)c.panY=my;if(c.panY<-my)c.panY=-my;" +
               "var tr=(c.scale<=1.01)?'none':'translate3d('+c.panX.toFixed(1)+'px,'+c.panY.toFixed(1)+'px,0) scale('+c.scale.toFixed(3)+')';" +
               "vp.style.overflow=(c.scale>1.01)?'hidden':'';" +
               "for(var i=0;i<imgs.length;i++){imgs[i].style.webkitTransformOrigin='50% 50%';imgs[i].style.transformOrigin='50% 50%';imgs[i].style.webkitTransform=tr;imgs[i].style.transform=tr;}" +
               "};c.vw=vw;return c;})()";
    }

    function applyCbzZoom(targetScale) {
        webView.evaluateJavaScript(
            "var _c=" + cbzHelperJs() + ";if(_c){" +
            "var ps=_c.scale>0?_c.scale:1.0;_c.scale=" + targetScale.toFixed(3) + ";" +
            "if(_c.scale<=1.01){_c.scale=1.0;_c.panX=0;_c.panY=0;}else{var k=_c.scale/ps;_c.panX*=k;_c.panY*=k;}" +
            "_c.apply();}"
        );
    }

    function panZoomedByKeyboardDelta(stepX, stepY) {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            pdfScrollView.panGpuBy(stepX * 1.15, stepY * 1.15);
        } else if (bookManager.currentFormat === "cbz" && readerPage.cbzZoomScale > 1.02) {
            var kbdW = (typeof bookManager !== "undefined" && bookManager.screenWidth > 0) ? bookManager.screenWidth : 1440;
            var dxFrac = (stepX * 0.65) / kbdW;
            var dyFrac = (stepY * 0.65) / kbdW;
            webView.evaluateJavaScript(
                "var _c=" + cbzHelperJs() + ";if(_c&&_c.scale>1.01){" +
                "_c.panX+=" + dxFrac.toFixed(5) + "*_c.vw;" +
                "_c.panY+=" + dyFrac.toFixed(5) + "*_c.vw;" +
                "_c.apply();}"
            );
        }
    }

    function scrollByDelta(deltaY) {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            var now = new Date().getTime();
            var va = pdfScrollView.viewableArea;
            if (pdfScrollView.kbdScrollTargetY < 0 || (now - pdfScrollView.kbdScrollLastTime) > 220) {
                pdfScrollView.kbdScrollTargetY = va.y;
            }
            var maxScrollY = Math.max(0, pdfScrollView.getPdfContentHeight() - va.height);
            pdfScrollView.kbdScrollTargetY = Math.max(0, Math.min(maxScrollY, pdfScrollView.kbdScrollTargetY + deltaY));
            pdfScrollView.kbdScrollLastTime = now;
            if ((now - pdfScrollView.kbdScrollLastSend) >= 12) {
                pdfKbdScrollFlushTimer.stop();
                pdfScrollView.kbdScrollLastSend = now;
                pdfScrollView.scrollToPoint(0, pdfScrollView.kbdScrollTargetY, ScrollAnimation.None);
            } else if (!pdfKbdScrollFlushTimer.running) {
                pdfKbdScrollFlushTimer.start();
            }
        } else {
            // EPUB / TXT / FB2 / PDF Reflow (WebView)
            if (bookManager.readingMode === "scroll") {
                webView.evaluateJavaScript("scrollByDelta(" + Math.round(deltaY) + ");");
            } else {
                // Paged mode
                if (deltaY > 30) turnNext();
                else if (deltaY < -30) turnPrev();
            }
        }
    }

    function scrollLineDown() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            bookManager.nextChapter();
        } else {
            webView.evaluateJavaScript("if (typeof scrollDown === 'function') scrollDown(); else window.scrollBy(0, 80);");
        }
    }

    function scrollLineUp() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            bookManager.prevChapter();
        } else {
            webView.evaluateJavaScript("if (typeof scrollUp === 'function') scrollUp(); else window.scrollBy(0, -80);");
        }
    }

    function increaseFont() {
        var newSize = bookManager.fontSize + 2;
        bookManager.setFontSize(newSize);
    }

    function decreaseFont() {
        var newSize = bookManager.fontSize - 2;
        bookManager.setFontSize(newSize);
    }

    function toggleTheme() {
        if (bookManager.isPdf && !bookManager.isPdfReflow) {
            bookManager.togglePdfInvert();
        } else {
            if (bookManager.theme === "dark") {
                bookManager.setTheme("sepia");
            } else if (bookManager.theme === "sepia") {
                bookManager.setTheme("light");
            } else {
                bookManager.setTheme("dark");
            }
        }
    }

    attachedObjects: [
        ComponentDefinition {
            id: hudFontOptionDef
            Option {}
        },
        ComponentDefinition {
            id: settingsSheetDef
            source: "asset:///SettingsSheet.qml"
        },
        ComponentDefinition {
            id: bookDetailSheetDef
            source: "asset:///BookDetailSheet.qml"
        },
        ComponentDefinition {
            id: tocSheetDef
            source: "asset:///TocSheet.qml"
        },
        ComponentDefinition {
            id: dictSheetDef
            source: "asset:///DictTranslateSheet.qml"
        },
        ComponentDefinition {
            id: pdfOcrTextSheetDef
            source: "asset:///PdfOcrTextSheet.qml"
        },
        ComponentDefinition {
            id: highlightSheetDef
            source: "asset:///HighlightSheet.qml"
        },
        ComponentDefinition {
            id: highlightNoteSheetDef
            source: "asset:///HighlightNoteSheet.qml"
        },
        ActionItem {
            id: pdfCropAction
            title: (bookManager.isPdfAutoCrop ? qsTr("Cắt lề PDF") + " ✓" : qsTr("Cắt lề PDF")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_crop.png"
            onTriggered: {
                bookManager.togglePdfAutoCrop();
                readerToast.body = bookManager.isPdfAutoCrop ?
                                   (qsTr("Đã bật cắt lề trắng PDF") + Retranslate.onLanguageChanged) :
                                   (qsTr("Đã tắt cắt lề trắng PDF") + Retranslate.onLanguageChanged);
                readerToast.show();
            }
        },
        ActionItem {
            id: pdfReflowAction
            title: (bookManager.isPdfReflow ? qsTr("PDF gốc") : qsTr("Dàn chữ (OCR)")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_text_mode.png"
            enabled: bookManager.pdfHasOcr || bookManager.hasPdfText || bookManager.isPdfReflow
            onTriggered: {
                bookManager.togglePdfReflow();
            }
        },
        ActionItem {
            id: pdfSelectTextAction
            title: qsTr("Chọn chữ (OCR)") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_highlight.png"
            enabled: bookManager.isPdf
            onTriggered: {
                readerPage.getPdfOcrTextSheet().openForPage(bookManager.currentChapterIndex);
            }
        },
        ActionItem {
            id: pdfRotateAction
            title: qsTr("Xoay trang 90°") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_rotate.png"
            onTriggered: {
                bookManager.rotatePdf();
            }
        },
        ActionItem {
            id: screenRotateAction
            title: (bookManager.isLandscape ? qsTr("Xoay màn hình dọc") : qsTr("Xoay màn hình ngang")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_rotate.png"
            onTriggered: {
                bookManager.setReaderLandscape(!bookManager.isLandscape);
            }
        },
        ActionItem {
            id: pdfInvertAction
            title: (bookManager.isPdfInverted ? qsTr("Đảo màu đêm") + " ✓" : qsTr("Đảo màu đêm")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_mode_dark.png"
            onTriggered: {
                bookManager.togglePdfInvert();
            }
        },
        ActionItem {
            id: pdfZoomToggleAction
            title: (pdfScrollView.gpuZoomScale > 1.05 ? qsTr("Cuộn liên tục") : qsTr("Phóng to trang")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_zoom_in.png"
            onTriggered: {
                if (pdfScrollView.gpuZoomScale > 1.05) {
                    pdfScrollView.setGpuZoom(1.0);
                } else {
                    pdfScrollView.setGpuZoom(2.0);
                }
            }
        },
        ActionItem {
            id: mangaModeActionItem
            title: (bookManager.mangaRtlMode ? qsTr("Manga RTL (Đang bật)") : qsTr("Manga RTL (Đang tắt)")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_page.png"
            onTriggered: {
                bookManager.mangaRtlMode = !bookManager.mangaRtlMode;
                bookManager.renderCurrentChapter();
                readerToast.body = bookManager.mangaRtlMode ? qsTr("Đã bật chế độ Manga (Phải qua Trái)") : qsTr("Đã tắt chế độ Manga (Trái qua Phải)");
                readerToast.show();
            }
        },
        ActionItem {
            id: highlightsAction
            title: qsTr("Dấu trang & Ghi chú") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_bookmarks.png"
            onTriggered: {
                readerPage.getHighlightSheet().open();
            }
        },
        ActionItem {
            id: ttsAction
            title: (ttsManager.active ? qsTr("Dừng (TTS)") : qsTr("Đọc (TTS)")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_tts.png"
            onTriggered: {
                bookManager.toggleTts();
            }
        },
        ActionItem {
            id: autoScrollAction
            title: (readerPage.autoScrollActive ? qsTr("Dừng") + " " + qsTr("Tự cuộn") : qsTr("Tự cuộn")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_scroll.png"
            onTriggered: {
                readerPage.toggleAutoScroll();
            }
        },
        ActionItem {
            id: dictAction
            title: qsTr("Từ điển") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_translate.png"
            onTriggered: {
                readerPage.getDictSheet().open();
            }
        },
        ActionItem {
            id: favActionItem
            property bool isBookFavorite: bookManager.isFavorite(bookManager.currentFilePath)
            title: (isBookFavorite ? qsTr("Bỏ yêu thích") : qsTr("Yêu thích")) + Retranslate.onLanguageChanged
            imageSource: isBookFavorite ? "asset:///icons/ic_star_filled.png" : "asset:///icons/ic_star.png"
            onTriggered: {
                var isFav = bookManager.toggleFavorite(bookManager.currentFilePath);
                favActionItem.isBookFavorite = isFav;
                readerToast.body = isFav ? (qsTr("Đã thêm vào yêu thích: ") + bookManager.currentBookTitle) : (qsTr("Đã bỏ yêu thích"));
                readerToast.show();
            }
        },
        ActionItem {
            id: focusModeActionItem
            title: (bookManager.focusModeEnabled ? qsTr("Chế độ Tập trung (Đang bật)") : qsTr("Chế độ Tập trung")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_focus.png"
            onTriggered: {
                bookManager.toggleFocusMode();
                readerToast.body = (bookManager.focusModeEnabled ? qsTr("Đã bật Chế độ Tập trung") : qsTr("Đã tắt Chế độ Tập trung")) + Retranslate.onLanguageChanged;
                readerToast.show();
            }
        },
        ActionItem {
            id: bionicAction
            title: (bookManager.bionicReading ? qsTr("Bionic Reading") + " ✓" : qsTr("Bionic Reading")) + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_bionic.png"
            onTriggered: {
                bookManager.setBionicReading(!bookManager.bionicReading);
            }
        },
        ActionItem {
            id: nextSeriesActionItem
            title: qsTr("Đọc tiếp tập kế") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_next.png"
            onTriggered: {
                var nb = bookManager.nextSeriesBook(bookManager.currentFilePath);
                if (nb && nb.filePath) {
                    readerPage.jumpHistory = [];
                    bookManager.openBook(nb.filePath);
                }
            }
        },
        ActionItem {
            id: infoAction
            title: qsTr("Thông tin") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_info.png"
            onTriggered: {
                readerPage.getBookDetailSheet().open();
            }
        },
        SystemToast {
            id: ttsToast
            body: ""
        },
        SystemToast {
            id: readerToast
            body: ""
        }
    ]

    actions: [
        // =====================================================================
        // ON-BAR ACTIONS (3 Essential Slots: Mục lục | Hiển thị Aa | Đánh dấu)
        // =====================================================================
        ActionItem {
            title: qsTr("Mục lục") + Retranslate.onLanguageChanged
            ActionBar.placement: ActionBarPlacement.OnBar
            imageSource: "asset:///icons/ic_toc.png"
            onTriggered: {
                readerPage.getTocSheet().open();
            }
        },
        ActionItem {
            title: qsTr("Hiển thị") + Retranslate.onLanguageChanged
            ActionBar.placement: ActionBarPlacement.OnBar
            imageSource: "asset:///icons/ic_display_panel.png"
            onTriggered: {
                readerPage.showDisplayHud = !readerPage.showDisplayHud;
            }
        },
        ActionItem {
            title: (bookManager.isCurrentChapterBookmarked ? qsTr("Bỏ dấu trang") : qsTr("Đánh dấu trang")) + Retranslate.onLanguageChanged
            ActionBar.placement: ActionBarPlacement.OnBar
            imageSource: bookManager.isCurrentChapterBookmarked ? "asset:///icons/ic_bookmark_filled.png" : "asset:///icons/ic_bookmark_add.png"
            onTriggered: {
                var isAdded = bookManager.toggleBookmarkCurrentPosition();
                readerToast.body = isAdded ? (qsTr("Đã đánh dấu trang: ") + bookManager.currentChapterTitle) : (qsTr("Đã bỏ dấu trang"));
                readerToast.show();
            }
        }
    ]
}
