package tera.lore

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material.MaterialTheme
import androidx.compose.material.LocalContentColor
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.withLink
import androidx.compose.material.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import org.commonmark.node.*

@Composable
internal fun MarkdownLore(content: String, compact: Boolean = false) {
    val document = remember(content) { parseLoreMarkdown(content) }
    MarkdownBlocks(document, compact)
}

@Composable
private fun MarkdownBlocks(parent: Node, compact: Boolean) {
    Column(verticalArrangement = Arrangement.spacedBy(if (compact) 5.dp else 8.dp)) {
        for (node in parent.children()) {
            when (node) {
                is Heading -> Text(
                    markdownInline(node),
                    style = if (compact) MaterialTheme.typography.subtitle1.copy(fontWeight = FontWeight.Bold)
                    else if (node.level <= 2) MaterialTheme.typography.h5 else MaterialTheme.typography.h6,
                )
                is Paragraph -> Text(markdownInline(node))
                is BulletList, is OrderedList -> {
                    val start = (node as? OrderedList)?.markerStartNumber ?: 1
                    node.children().forEachIndexed { index, item ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(if (node is OrderedList) "${start + index}." else "•")
                            Box(Modifier.weight(1f)) { MarkdownBlocks(item, compact) }
                        }
                    }
                }
                is BlockQuote -> Box(Modifier.padding(start = 12.dp)) { MarkdownBlocks(node, compact) }
                is FencedCodeBlock -> CodeLore(node.literal)
                is IndentedCodeBlock -> CodeLore(node.literal)
                is ThematicBreak -> androidx.compose.material.Divider()
                is HtmlBlock -> Text(node.literal)
            }
        }
    }
}

@Composable
private fun CodeLore(code: String) {
    Text(
        code.trimEnd(),
        modifier = Modifier.fillMaxWidth().background(LocalContentColor.current.copy(alpha = 0.10f)).padding(10.dp),
        fontFamily = FontFamily.Monospace,
    )
}

private fun markdownInline(parent: Node) = buildAnnotatedString {
    fun appendNode(node: Node) {
        when (node) {
            is org.commonmark.node.Text -> append(node.literal)
            is Code -> withStyle(SpanStyle(fontFamily = FontFamily.Monospace)) { append(node.literal) }
            is SoftLineBreak -> append(' ')
            is HardLineBreak -> append('\n')
            is HtmlInline -> append(node.literal)
            is Emphasis -> withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { node.children().forEach(::appendNode) }
            is StrongEmphasis -> withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { node.children().forEach(::appendNode) }
            is Link -> {
                val url = runCatching { java.net.URI(node.destination) }.getOrNull()
                if (url?.scheme in listOf("http", "https") && url?.host != null && url.userInfo == null) {
                    withLink(LinkAnnotation.Url(node.destination, TextLinkStyles(
                        style = SpanStyle(textDecoration = TextDecoration.Underline),
                    ))) { node.children().forEach(::appendNode) }
                } else node.children().forEach(::appendNode)
            }
            else -> node.children().forEach(::appendNode)
        }
    }
    parent.children().forEach(::appendNode)
}

private fun Node.children(): Sequence<Node> = generateSequence(firstChild) { it.next }
