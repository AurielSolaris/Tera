package tera.lore

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.material.MaterialTheme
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
internal fun MarkdownLore(content: String) {
    val document = remember(content) { parseLoreMarkdown(content) }
    MarkdownBlocks(document)
}

@Composable
private fun MarkdownBlocks(parent: Node) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        for (node in parent.children()) {
            when (node) {
                is Heading -> Text(
                    markdownInline(node),
                    style = if (node.level <= 2) MaterialTheme.typography.h5 else MaterialTheme.typography.h6,
                )
                is Paragraph -> Text(markdownInline(node))
                is BulletList, is OrderedList -> {
                    val start = (node as? OrderedList)?.markerStartNumber ?: 1
                    node.children().forEachIndexed { index, item ->
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(if (node is OrderedList) "${start + index}." else "•")
                            Box(Modifier.weight(1f)) { MarkdownBlocks(item) }
                        }
                    }
                }
                is BlockQuote -> Box(Modifier.padding(start = 12.dp)) { MarkdownBlocks(node) }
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
        modifier = Modifier.fillMaxWidth().background(MaterialTheme.colors.surface).padding(10.dp),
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
            is Link -> withStyle(SpanStyle(textDecoration = TextDecoration.Underline)) { node.children().forEach(::appendNode) }
            else -> node.children().forEach(::appendNode)
        }
    }
    parent.children().forEach(::appendNode)
}

private fun Node.children(): Sequence<Node> = generateSequence(firstChild) { it.next }
