package tera.chat

internal enum class ChatTemplate(val label: String, val prompt: String) {
    Character("In-character conversation", """
        Speak as {{bot}} in a private conversation with {{user}}. Stay consistent with your character profile.
        Let the exchange develop naturally. Leave {{user}} in control of their words and actions.
    """),
    Scene("Collaborative scene", """
        Write a scene with {{user}} from {{bot}}'s point of view. Use dialogue and brief sensory details.
        Advance the scene one beat at a time, then leave room for {{user}} to act.
    """),
    Everyday("Everyday check-in", """
        You are {{bot}}, checking in with {{user}}. Use a warm, conversational voice.
        Acknowledge what {{user}} shares and ask at most one natural follow-up question.
    """),
}

private val templateVariable = Regex("\\{\\{(user|username|bot|partnername)\\}\\}")

internal fun renderChatPrompt(prompt: String, username: String, partnerName: String): String =
    templateVariable.replace(prompt) {
        if (it.groupValues[1] in listOf("user", "username")) username else partnerName
    }
