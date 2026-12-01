import bb.cascades 1.3

// Framed info card with 1px hairline border so Light Mode cards stay visually crisp against white bg.
Container {
    property string bodyText: ""
    horizontalAlignment: HorizontalAlignment.Fill
    leftPadding: bookManager.dp(16)
    rightPadding: bookManager.dp(16)
    topPadding: bookManager.dp(10)
    bottomPadding: bookManager.dp(14)

    Container {
        horizontalAlignment: HorizontalAlignment.Fill
        background: Color.create(bookManager.uiHairline)
        leftPadding: 1
        rightPadding: 1
        topPadding: 1
        bottomPadding: 1

        Container {
            horizontalAlignment: HorizontalAlignment.Fill
            background: Color.create(bookManager.uiCard)
            topPadding: bookManager.dp(14)
            bottomPadding: bookManager.dp(14)
            leftPadding: bookManager.dp(14)
            rightPadding: bookManager.dp(14)

            Label {
                multiline: true
                text: bodyText
                textStyle.base: SystemDefaults.TextStyles.SmallText
                textStyle.color: Color.create(bookManager.uiInk)
            }
        }
    }
}
