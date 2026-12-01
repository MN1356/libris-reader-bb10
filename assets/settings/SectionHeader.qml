import bb.cascades 1.3

// Theme-safe section header replacing stock Header so Light Mode never inherits dark OS divider lines.
Container {
    property string title: ""
    horizontalAlignment: HorizontalAlignment.Fill
    background: Color.create(bookManager.uiSurface)
    layout: StackLayout {
        orientation: LayoutOrientation.TopToBottom
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        preferredHeight: 1
        background: Color.create(bookManager.uiHairline)
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        leftPadding: bookManager.dp(16)
        rightPadding: bookManager.dp(16)
        topPadding: bookManager.dp(8)
        bottomPadding: bookManager.dp(7)

        Label {
            text: title
            textStyle.fontSize: FontSize.XXSmall
            textStyle.fontWeight: FontWeight.Bold
            textStyle.color: Color.create(bookManager.uiMuted)
        }
    }

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        preferredHeight: 1
        background: Color.create(bookManager.uiHairline)
    }
}
