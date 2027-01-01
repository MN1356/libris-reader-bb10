import bb.cascades 1.3
import bb.cascades.pickers 1.0
import bb.system 1.2

TabbedPane {
    id: rootTabbedPane

    // =========================================================================
    // NATIVE CASCADES LEFT-SWIPE DRAWER SIDEBAR (5 Fixed Tabs for Libris)
    // =========================================================================
    showTabsOnActionBar: false
    peekEnabled: !bookManager.isReaderActive
    activeTab: recentTab

    Menu.definition: MenuDefinition {
        id: rootAppMenu
        objectName: "rootAppMenu"
        helpAction: HelpActionItem {
            objectName: "menuHelpAction"
            title: qsTr("Giới Thiệu") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_info.png"
            onTriggered: {
                rootTabbedPane.showAbout();
            }
        }
        settingsAction: SettingsActionItem {
            objectName: "menuSettingsAction"
            title: qsTr("Cài Đặt") + Retranslate.onLanguageChanged
            imageSource: "asset:///icons/ic_settings.png"
            onTriggered: {
                if (bookManager.isReaderActive && navPane.top && typeof navPane.top.openSettingsSheet === "function") {
                    navPane.top.openSettingsSheet(false);
                } else {
                    rootTabbedPane.openSettings();
                }
            }
        }
        actions: [
            ActionItem {
                objectName: "menuImportAction"
                title: qsTr("Nhập sách") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_import.png"
                onTriggered: {
                    rootTabbedPane.openImport();
                }
            },
            ActionItem {
                objectName: "menuContextAction"
                title: (bookManager.isReaderActive ? qsTr("Trang chủ") : qsTr("Quét lại")) + Retranslate.onLanguageChanged
                imageSource: bookManager.isReaderActive ? "asset:///icons/ic_home.png" : "asset:///icons/ic_refresh.png"
                onTriggered: {
                    if (bookManager.isReaderActive) {
                        rootTabbedPane.switchToTab("home");
                    } else {
                        bookManager.scanLibrary();
                    }
                }
            },
            ActionItem {
                objectName: "menuExitAction"
                title: qsTr("Thoát") + Retranslate.onLanguageChanged
                imageSource: "asset:///icons/ic_exit.png"
                onTriggered: {
                    rootTabbedPane.promptExit();
                }
            }
        ]
    }

    property variant activeSettingsSheet: null
    property variant activeAboutSheet: null
    property variant activeReadingStatsSheet: null
    property variant activeOpdsSheet: null
    property variant activeWifiDropSheet: null
    property variant activeImportSheet: null
    property variant lastContentTab: null
    property alias filePicker: filePicker
    property alias navPane: navPane
    property alias recentTab: recentTab
    property alias shelfTab: shelfTab
    property alias highlightTab: highlightTab
    property alias browserTab: browserTab

    property string pendingExternalPath: ""
    property variant _warmReader: null

    function restoreReaderFocusIfActive() {
        if (bookManager.isReaderActive && navPane.top && typeof navPane.top.initFocus === "function") {
            navPane.top.initFocus();
        }
    }

    function openSettings() {
        if (bookManager.isReaderActive && navPane.top && typeof navPane.top.openSettingsSheet === "function") {
            navPane.top.openSettingsSheet(false);
            return;
        }
        if (!activeSettingsSheet) {
            activeSettingsSheet = settingsSheetDef.createObject(rootTabbedPane);
            activeSettingsSheet.closed.connect(rootTabbedPane.restoreReaderFocusIfActive);
        }
        if (activeSettingsSheet) {
            activeSettingsSheet.open();
        }
    }

    function showAbout() {
        if (!activeAboutSheet) {
            activeAboutSheet = aboutSheetDef.createObject(rootTabbedPane);
            activeAboutSheet.closed.connect(function() {
                if (activeAboutSheet) {
                    activeAboutSheet.destroy();
                    activeAboutSheet = null;
                }
                rootTabbedPane.restoreReaderFocusIfActive();
            });
        }
        activeAboutSheet.open();
    }

    function openReadingStats() {
        if (!activeReadingStatsSheet) {
            activeReadingStatsSheet = readingStatsSheetDef.createObject(rootTabbedPane);
            activeReadingStatsSheet.closed.connect(function() {
                if (activeReadingStatsSheet) {
                    activeReadingStatsSheet.destroy();
                    activeReadingStatsSheet = null;
                }
            });
        }
        activeReadingStatsSheet.open();
    }

    function openFilePicker() {
        filePicker.open();
    }

    function openWifiDrop() {
        if (!activeWifiDropSheet) {
            activeWifiDropSheet = wifiDropSheetDef.createObject(rootTabbedPane);
            activeWifiDropSheet.closed.connect(function() {
                if (activeWifiDropSheet) {
                    activeWifiDropSheet.destroy();
                    activeWifiDropSheet = null;
                }
            });
        }
        activeWifiDropSheet.open();
    }

    function openOpds() {
        if (!activeOpdsSheet) {
            activeOpdsSheet = opdsSheetDef.createObject(rootTabbedPane);
            activeOpdsSheet.closed.connect(function() {
                if (activeOpdsSheet) {
                    activeOpdsSheet.destroy();
                    activeOpdsSheet = null;
                }
            });
        }
        activeOpdsSheet.open();
    }

    function openImport() {
        if (!activeImportSheet) {
            activeImportSheet = importSheetDef.createObject(rootTabbedPane);
            activeImportSheet.closed.connect(function() {
                if (activeImportSheet) {
                    activeImportSheet.destroy();
                    activeImportSheet = null;
                }
                rootTabbedPane.restoreReaderFocusIfActive();
            });
        }
        activeImportSheet.open();
    }

    function ensureTabLoaded(tab) {
        if (!tab || tab.content) return;
        if (tab === shelfTab) {
            tab.content = libraryPageDef.createObject(shelfTab);
        } else if (tab === highlightTab) {
            tab.content = highlightPageDef.createObject(highlightTab);
        } else if (tab === browserTab) {
            tab.content = browserPageDef.createObject(browserTab);
        }
    }

    function promptExit() {
        exitConfirmDialog.show();
    }

    function switchToTab(tabName) {
        if (tabName === "stats" || tabName === "progress") {
            rootTabbedPane.openReadingStats();
        } else if (tabName === "home") {
            if (navPane.count() > 1 && navPane.top && navPane.top !== recentPage) {
                if (typeof navPane.top.dismissOpeningBook === "function") {
                    navPane.top.dismissOpeningBook();
                } else {
                    navPane.pop();
                }
            }
            rootTabbedPane.activeTab = recentTab;
        } else if (tabName === "reading" || tabName === "recent") {
            rootTabbedPane.activeTab = recentTab;
        } else if (tabName === "highlight" || tabName === "highlights" || tabName === "bookmark" || tabName === "bookmarks") {
            ensureTabLoaded(highlightTab);
            rootTabbedPane.activeTab = highlightTab;
        } else if (tabName === "shelf" || tabName === "library") {
            bookManager.setMainViewMode("shelf");
            ensureTabLoaded(shelfTab);
            rootTabbedPane.activeTab = shelfTab;
        } else if (tabName === "browser") {
            bookManager.setMainViewMode("browser");
            bookManager.refreshBrowserIfDirty();
            ensureTabLoaded(browserTab);
            rootTabbedPane.activeTab = browserTab;
        } else if (tabName === "wifi") {
            rootTabbedPane.openWifiDrop();
        } else if (tabName === "opds") {
            rootTabbedPane.openOpds();
        } else if (tabName === "import") {
            rootTabbedPane.openImport();
        }
        rootTabbedPane.resetSidebarState();
    }

    function openBookWithLoading(filePath) {
        console.log("[main.qml] openBookWithLoading called with:", filePath);
        if (!filePath) return;
        warmReaderTimer.stop();

        rootTabbedPane.activeTab = recentTab;
        rootTabbedPane.resetSidebarState();

        if (navPane.count() > 1 && navPane.top && navPane.top !== recentPage) {
            if (bookManager.currentFilePath === filePath) {
                console.log("[main.qml] Book is already currently open:", filePath);
                return;
            }
            pendingExternalPath = filePath;
            if (typeof navPane.top.dismissOpeningBook === "function") {
                navPane.top.dismissOpeningBook();
            } else {
                navPane.pop();
            }
            return;
        }

        bookManager.setIsLoadingBook(true);
        bookManager.startWatchdog(2500);
        var tOpen0 = Date.now();

        if (bookManager.openBook(filePath)) {
            var reader = rootTabbedPane._warmReader;
            rootTabbedPane._warmReader = null;
            if (!reader) {
                reader = readerDefinition.createObject(navPane);
            }
            if (reader) {
                reader.navPane = navPane;
                if (typeof reader.activateForBook === "function") {
                    reader.activateForBook();
                }
                navPane.push(reader);
                if (typeof reader.initFocus === "function") {
                    reader.initFocus();
                }
                console.log("[Perf] openBookWithLoading ms:", Date.now() - tOpen0, "ext:", bookManager.currentFormat, "chapters:", bookManager.totalChapters);
                bookManager.setIsLoadingBook(false);
                bookManager.setIsReaderActive(true);
            } else {
                var errDetail = "";
                if (typeof readerDefinition.errorMessage === "function") {
                    errDetail = readerDefinition.errorMessage();
                } else if (typeof readerDefinition.errorString === "function") {
                    errDetail = readerDefinition.errorString();
                }
                console.log("[ERROR] Failed to instantiate readerDefinition! Error:", errDetail);
                bookManager.stopWatchdog();
                bookManager.setIsLoadingBook(false);
                errorToast.body = (errDetail && errDetail.length > 0) ?
                    (qsTr("Không thể khởi tạo giao diện đọc sách:\n") + errDetail + Retranslate.onLanguageChanged) :
                    (qsTr("Không thể khởi tạo giao diện đọc sách") + Retranslate.onLanguageChanged);
                errorToast.show();
            }
        } else {
            console.log("[ERROR] bookManager.openBook returned false for:", filePath);
            bookManager.stopWatchdog();
            bookManager.setIsLoadingBook(false);
            errorToast.body = qsTr("Không thể mở sách. File có thể bị hỏng hoặc không được hỗ trợ.") + Retranslate.onLanguageChanged;
            errorToast.show();
        }
    }

    onCreationCompleted: {
        console.log("[main.qml] onCreationCompleted: connecting app signals");
        lastContentTab = recentTab;
        app.openBookRequested.connect(rootTabbedPane.openBookWithLoading);
        app.switchToTabRequested.connect(rootTabbedPane.switchToTab);
        app.showAboutRequested.connect(rootTabbedPane.showAbout);
        app.openSettingsRequested.connect(rootTabbedPane.openSettings);
        app.openReadingStatsRequested.connect(rootTabbedPane.openReadingStats);
        app.openFilePickerRequested.connect(rootTabbedPane.openFilePicker);
        app.openWifiDropRequested.connect(rootTabbedPane.openWifiDrop);
        app.openOpdsRequested.connect(rootTabbedPane.openOpds);
        app.promptExitRequested.connect(rootTabbedPane.promptExit);
        bookManager.promptExitRequested.connect(rootTabbedPane.promptExit);
        warmReaderTimer.start();
    }

    function openBookExternal(filePath) {
        console.log("[main.qml] openBookExternal called with:", filePath);
        openBookWithLoading(filePath);
    }

    onActiveTabChanged: {
        if (!activeTab) return;
        console.log("[main.qml] Active tab changed:", activeTab.title);
        rootTabbedPane.resetSidebarState();
        if (activeTab === statsTab) {
            restoreTabTimer.restart();
            openReadingStats();
            return;
        }
        lastContentTab = activeTab;
        ensureTabLoaded(activeTab);
        if (activeTab === recentTab) {
            bookManager.refreshStats();
            var isReading = (navPane && navPane.count() > 1 && navPane.top !== recentPage);
            bookManager.setIsReaderActive(isReading);
        } else {
            bookManager.setIsReaderActive(false);
            bookManager.resetReaderOrientation();
            if (activeTab === shelfTab) {
                bookManager.setMainViewMode("shelf");
            } else if (activeTab === browserTab) {
                bookManager.setMainViewMode("browser");
                bookManager.refreshBrowserIfDirty();
            } else if (activeTab === highlightTab) {
                if (highlightTab.content && typeof highlightTab.content.reloadHighlights === "function") {
                    highlightTab.content.reloadHighlights();
                }
            }
        }
    }

    // =========================================================================
    // TAB 1: ĐANG ĐỌC (HOME) - Editorial Dashboard & Continue Reading
    // =========================================================================
    Tab {
        id: recentTab
        title: qsTr("Trang chủ") + Retranslate.onLanguageChanged
        imageSource: "asset:///icons/ic_home.png"

        NavigationPane {
            id: navPane
            backButtonsVisible: false
            peekEnabled: false

            function openSettings() { rootTabbedPane.openSettings(); }
            function showAbout() { rootTabbedPane.showAbout(); }
            function openFilePicker() { rootTabbedPane.openFilePicker(); }
            function openSidebar() {
                rootTabbedPane.sidebarState = (rootTabbedPane.sidebarVisualState === SidebarVisualState.VisibleFull)
                    ? SidebarState.Hidden
                    : SidebarState.VisibleFull;
            }

            RecentPage {
                id: recentPage
            }

            onTopChanged: {
                bookManager.setIsLoadingBook(false);
                var isReaderOnTop = (navPane.count() > 1 && navPane.top !== recentPage && rootTabbedPane.activeTab === recentTab);
                bookManager.setIsReaderActive(isReaderOnTop);
            }

            onPushTransitionEnded: {
                if (typeof page.initFocus === "function") {
                    page.initFocus();
                }
            }

            onPopTransitionEnded: {
                if (page && page !== recentPage) {
                    if (typeof page.cleanup === "function") {
                        page.cleanup();
                    }
                    bookManager.saveCurrentProgress();
                    bookManager.setIsReaderActive(false);
                    bookManager.resetReaderOrientation();
                    bookManager.stopWatchdog();
                    bookManager.setIsLoadingBook(false);
                    page.destroy();
                    bookManager.releaseReaderMemory();
                    bookManager.refreshStats();
                }
                if (pendingExternalPath !== "") {
                    var nextPath = pendingExternalPath;
                    pendingExternalPath = "";
                    rootTabbedPane.openBookWithLoading(nextPath);
                } else {
                    warmReaderTimer.interval = 2500;
                    warmReaderTimer.start();
                }
            }
        }
    }

    // =========================================================================
    // TAB 2: THƯ VIỆN (LIBRARY)
    // =========================================================================
    Tab {
        id: shelfTab
        title: qsTr("Tủ Sách") + Retranslate.onLanguageChanged
        imageSource: "asset:///icons/ic_library.png"
    }

    // =========================================================================
    // TAB 3: GHI CHÚ & DẤU TRANG (NOTES & BOOKMARKS)
    // =========================================================================
    Tab {
        id: highlightTab
        title: qsTr("Ghi chú") + Retranslate.onLanguageChanged
        imageSource: "asset:///icons/ic_highlight.png"
    }

    // =========================================================================
    // TAB 4: THƯ MỤC (FILES)
    // =========================================================================
    Tab {
        id: browserTab
        title: qsTr("Thư mục") + Retranslate.onLanguageChanged
        imageSource: "asset:///icons/ic_folder.png"
    }

    // =========================================================================
    // TAB 5: HÀNH ĐỘNG NHANH (Tiến độ)
    // =========================================================================
    Tab {
        id: statsTab
        title: qsTr("Tiến Độ") + Retranslate.onLanguageChanged
        imageSource: "asset:///icons/ic_calendar.png"
        Page { actionBarVisibility: ChromeVisibility.Hidden; Container { background: Color.create(bookManager.uiBg) } }
    }

    // =========================================================================
    // ATTACHED OBJECTS & DIALOGS
    // =========================================================================
    attachedObjects: [
        Timer {
            id: restoreTabTimer
            interval: 1
            repeat: false
            onTriggered: {
                if (rootTabbedPane.lastContentTab) {
                    rootTabbedPane.activeTab = rootTabbedPane.lastContentTab;
                } else {
                    rootTabbedPane.activeTab = rootTabbedPane.recentTab;
                }
            }
        },
        Timer {
            id: warmReaderTimer
            interval: 1200
            repeat: false
            onTriggered: {
                if (!rootTabbedPane._warmReader && navPane.count() <= 1) {
                    rootTabbedPane._warmReader = readerDefinition.createObject(navPane);
                }
            }
        },
        SystemToast {
            id: blockedToast
            position: SystemUiPosition.MiddleCenter
        },
        SystemToast {
            id: errorToast
            position: SystemUiPosition.MiddleCenter
        },
        SystemDialog {
            id: exitConfirmDialog
            title: qsTr("Thoát Libris") + Retranslate.onLanguageChanged
            body: qsTr("Bạn có muốn lưu tiến độ đọc và thoát hoàn toàn ứng dụng không?") + Retranslate.onLanguageChanged
            confirmButton.label: qsTr("Thoát") + Retranslate.onLanguageChanged
            cancelButton.label: qsTr("Hủy") + Retranslate.onLanguageChanged
            onFinished: {
                if (value === SystemUiResult.ConfirmButtonSelection) {
                    app.exitApp();
                }
            }
        },
        FilePicker {
            id: filePicker
            type: FileType.Other
            title: qsTr("Chọn sách để mở") + Retranslate.onLanguageChanged
            filter: ["*.epub", "*.txt", "*.md", "*.markdown", "*.html", "*.htm", "*.fb2", "*.pdf", "*.djvu", "*.djv", "*.cbz", "*.mobi", "*.azw", "*.azw3", "*.kf8", "*.prc"]
            directories: [
                "/accounts/1000/removable/sdcard2",
                "/accounts/1000/removable/sdcard2/Book",
                "/accounts/1000/removable/sdcard2/books",
                "/accounts/1000/removable/sdcard2/documents",
                "/accounts/1000/removable/sdcard2/download",
                "/accounts/1000/removable/sdcard",
                "/accounts/1000/removable/sdcard/Book",
                "/accounts/1000/shared/documents",
                "/accounts/1000/shared/books",
                "/accounts/1000/shared/Book",
                "/accounts/1000/shared/downloads"
            ]
            onFileSelected: {
                if (selectedFiles.length > 0) {
                    rootTabbedPane.openBookWithLoading(selectedFiles[0]);
                }
            }
        },
        ComponentDefinition {
            id: settingsSheetDef
            source: "asset:///SettingsSheet.qml"
        },
        ComponentDefinition {
            id: aboutSheetDef
            source: "asset:///AboutSheet.qml"
        },
        ComponentDefinition {
            id: readingStatsSheetDef
            source: "asset:///ReadingStatsSheet.qml"
        },
        ComponentDefinition {
            id: opdsSheetDef
            source: "asset:///OpdsSheet.qml"
        },
        ComponentDefinition {
            id: wifiDropSheetDef
            source: "asset:///WiFiDropSheet.qml"
        },
        ComponentDefinition {
            id: importSheetDef
            source: "asset:///ImportSheet.qml"
        },
        ComponentDefinition {
            id: readerDefinition
            source: "asset:///ReaderPage.qml"
        },
        ComponentDefinition {
            id: libraryPageDef
            source: "asset:///LibraryPage.qml"
        },
        ComponentDefinition {
            id: highlightPageDef
            source: "asset:///HighlightPage.qml"
        },
        ComponentDefinition {
            id: browserPageDef
            source: "asset:///BrowserPage.qml"
        }
    ]
}
