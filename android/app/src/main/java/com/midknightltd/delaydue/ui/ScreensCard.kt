package com.midknightltd.delaydue.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import com.midknightltd.delaydue.data.caseField
import com.midknightltd.delaydue.data.optionalText
import kotlinx.serialization.json.JsonObject

@Composable
internal fun TariffCardScreen(card: JsonObject?, nav: NavState) {
    ScreenFrame(title = S("card.title"), onBack = { nav.back() }) {
        if (card == null) Text(S("card.missing"), style = Type.body)
        else CardBox {
            Column(verticalArrangement = Arrangement.spacedBy(Tokens.inner)) {
                Text(card.caseField("topic"), style = Type.heading)
                Text(card.caseField("quote"), style = Type.body)
                val page = card.optionalText("page")
                Text(if (page == null) S("card.no_page") else S("card.page", "page" to page), style = Type.small)
            }
        }
    }
}
