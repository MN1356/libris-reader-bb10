import bb.cascades 1.3

Page {
    id: displaySettingsPage

    signal backRequested()

    titleBar: TitleBar {
        title: qsTr("Hiển thị & Giao diện") + Retranslate.onLanguageChanged
        appearance: TitleBarAppearance.Plain
    }

    function cleanup() {
        if (displaySettingsContent && typeof displaySettingsContent.cleanup === "function") {
            displaySettingsContent.cleanup();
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
                        if (layoutFrame.height > 0) displaySettingsContent.minHeight = layoutFrame.height;
                    }
                }
            ]

            DisplaySettingsContent {
                id: displaySettingsContent
                bottomPadding: bookManager.dp(24)
            }
        }
    }
}
