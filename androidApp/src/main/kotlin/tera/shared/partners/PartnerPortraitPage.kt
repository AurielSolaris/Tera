package tera.partners

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.MaterialTheme
import androidx.compose.material.Surface
import androidx.compose.material.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import tera.AppTheme
import tera.appearance.PortraitPalette
import tera.appearance.PortraitHero
import tera.appearance.rememberPortraitAppearance

@Composable
internal fun PartnerPortraitPage(
    partner: Partner,
    theme: AppTheme,
    decodePhoto: (ByteArray) -> ImageBitmap?,
) {
    val appearance = rememberPortraitAppearance(partner.avatar, theme, MaterialTheme.colors.isLight, decodePhoto)
    val colors = appearance.colors
    val identity = listOfNotNull(
        partner.name.takeIf { partner.displayName != null && it != partner.title }?.let { "Name" to it },
        partner.age?.let { "Age" to it },
        partner.race?.let { "Race" to it },
        partner.gender?.let { "Gender" to it },
        partner.pronouns?.let { "Pronouns" to it },
        partner.anniversary?.let {
            "Anniversary" to it.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM))
        },
    )
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Color(colors.canvas)).padding(8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        PortraitHero(partner.title, appearance)

        Column(
            Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                partner.title,
                modifier = Modifier.semantics { heading() },
                style = MaterialTheme.typography.h4,
                color = Color(colors.ink),
                textAlign = TextAlign.Center,
            )
            Surface(color = Color(colors.badge), shape = RoundedCornerShape(50)) {
                Text(
                    partner.relationshipTitle,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 7.dp),
                    style = MaterialTheme.typography.body2,
                    fontWeight = FontWeight.SemiBold,
                    color = Color(colors.accent),
                    textAlign = TextAlign.Center,
                )
            }
        }

        if (partner.description.isNotBlank()) {
            PortraitSection("About", colors) {
                Text(partner.description, color = Color(colors.ink), style = MaterialTheme.typography.body1.copy(lineHeight = 25.sp))
            }
        }

        if (identity.isNotEmpty()) {
            PortraitSection("Details", colors) {
                @OptIn(ExperimentalLayoutApi::class)
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    maxItemsInEachRow = 2,
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                ) {
                    for ((label, value) in identity) {
                        Column(Modifier.widthIn(min = 96.dp).weight(1f)) {
                            Text(label, color = Color(colors.label), style = MaterialTheme.typography.body2)
                            Text(value, color = Color(colors.ink), style = MaterialTheme.typography.body1, fontWeight = FontWeight.Medium)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PortraitSection(title: String, colors: PortraitPalette, content: @Composable () -> Unit) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = Color(colors.panel),
        shape = RoundedCornerShape(18.dp),
        border = BorderStroke(1.dp, Color(colors.accent).copy(alpha = 0.26f)),
    ) {
        Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(title, modifier = Modifier.semantics { heading() }, color = Color(colors.accent), style = MaterialTheme.typography.h6)
            content()
        }
    }
}
