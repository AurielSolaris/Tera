package tera

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.background
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.border
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import java.io.InputStream
import java.time.LocalTime
import kotlinx.coroutines.delay
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import tera.alarms.AlarmStore
import tera.alarms.AlarmScreen
import tera.alarms.AlarmTimeFields
import tera.alarms.UpcomingHomeAlarms
import tera.appearance.PortraitHero
import tera.appearance.rememberPortraitAppearance
import tera.backup.BackupImporter
import tera.backup.ImportBackupDialog
import tera.chat.ChatScreen
import tera.chat.ChatSession
import tera.chat.ChatStore
import tera.gallery.GalleryPng
import tera.gallery.GalleryStore
import tera.gallery.PartnerGallery
import tera.lore.LoreDocumentSource
import tera.lore.LorePdfPage
import tera.lore.LoreScreen
import tera.lore.LoreStore
import tera.materials.TeraMaterial
import tera.materials.glassmorphism.liquidGlass
import tera.materials.glassmorphism.liquidGlassTint
import tera.partners.PartnerEditor
import tera.partners.Partner
import tera.partners.PartnerDetail
import tera.partners.PartnerHub
import tera.partners.PartnerProgress
import tera.partners.adjacentPartner
import tera.partners.PartnerStore
import tera.worlds.WorldStore

@Composable
fun TeraApp(
    initialProfile: Result<UserProfile?>,
    onSave: (UserProfile) -> Unit,
    onUpdate: (UserProfile) -> Unit,
    partners: PartnerStore,
    lore: LoreStore,
    worlds: WorldStore,
    alarms: AlarmStore,
    chats: ChatStore,
    galleries: GalleryStore,
    pickGalleryImages: @Composable ((List<() -> GalleryPng>) -> Unit) -> () -> Unit,
    decodeGalleryPhoto: (ByteArray) -> ImageBitmap?,
    buildGalleryPreview: (ByteArray) -> ByteArray,
    partnerPhotoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    alarmsChanged: () -> Unit = {},
    alarmMonitor: @Composable (String) -> Unit = {},
    alarmControls: @Composable (String) -> Unit = {},
    alarmTonePicker: @Composable (String, (String) -> Unit) -> Unit = { _, _ -> },
    alarmTimePicker: @Composable (LocalTime, (LocalTime) -> Unit) -> Unit = { time, select -> AlarmTimeFields(time, select) },
    pickLoreDocument: @Composable ((LoreDocumentSource) -> Unit) -> () -> Unit,
    extractLorePdf: (ByteArray) -> List<LorePdfPage>,
    backupImporter: BackupImporter,
    pickBackupFile: @Composable ((() -> InputStream) -> Unit) -> () -> Unit,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    photoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    headingFont: FontFamily,
    bodyFont: FontFamily,
    modifier: Modifier = Modifier,
    externalBackup: (() -> InputStream)? = null,
    onExternalBackupClosed: () -> Unit = {},
    initialMaterial: TeraMaterial = TeraMaterial.Solid,
    onMaterialChange: (TeraMaterial) -> Unit = {},
    initialMode: ColorMode = ColorMode.Light,
    onModeChange: (ColorMode) -> Unit = {},
    initialTheme: AppTheme? = null,
    onThemeChange: (AppTheme) -> Unit = {},
    handleBack: @Composable (enabled: Boolean, onBack: () -> Unit) -> Unit = { _, _ -> },
) {
    var profile by remember { mutableStateOf(initialProfile.getOrNull()) }
    var theme by rememberSaveable { mutableStateOf(initialTheme ?: profile?.theme ?: AppTheme.sapphireMist) }
    var material by rememberSaveable { mutableStateOf(initialMaterial) }
    val selectMaterial: (TeraMaterial) -> Unit = {
        onMaterialChange(it)
        material = it
    }
    var mode by rememberSaveable { mutableStateOf(initialMode) }
    var importOpen by rememberSaveable { mutableStateOf(false) }
    var importRevision by remember { mutableIntStateOf(0) }
    MaterialTheme(
        colors = theme.colors(mode).let { colors ->
            if (!colors.isLight) return@let colors
            if (material == TeraMaterial.Glassmorphism) {
                val ink = when (theme) {
                    AppTheme.roseQuartz -> Color(0xFF382031)
                    AppTheme.sapphireMist -> Color(0xFF192A45)
                }
                colors.copy(
                    primary = theme.liquidGlassTint(),
                    onPrimary = Color.White,
                    onBackground = ink,
                    onSurface = ink,
                    error = Color(0xFF9F2237),
                )
            } else {
                colors
            }
        },
        typography = teraTypography(headingFont, bodyFont),
        shapes = Shapes(
            small = RoundedCornerShape(12.dp),
            medium = RoundedCornerShape(16.dp),
            large = RoundedCornerShape(24.dp),
        ),
    ) {
        Surface(Modifier.fillMaxSize(), color = MaterialTheme.colors.background) {
            Box(modifier.fillMaxSize()) {
                val saved = profile
                when {
                    initialProfile.isFailure -> Box(
                        Modifier.fillMaxSize().padding(24.dp),
                        contentAlignment = Alignment.Center,
                    ) { Text("Could not open your local profile. Reopen Tera to try again.") }
                    saved == null -> Onboarding(theme, { theme = it }, material, { importOpen = true }) {
                        onSave(it)
                        profile = it
                    }
                    else -> Dashboard(
                        profile = saved,
                        theme = theme,
                        mode = mode,
                        material = material,
                        selectTheme = {
                            onThemeChange(it)
                            theme = it
                        },
                        selectMode = {
                            onModeChange(it)
                            mode = it
                        },
                        selectMaterial = selectMaterial,
                        handleBack = handleBack,
                        onUpdate = {
                            onUpdate(it)
                            profile = it
                        },
                        partners = partners,
                        lore = lore,
                        worlds = worlds,
                        alarms = alarms,
                        chats = chats,
                        galleries = galleries,
                        pickGalleryImages = pickGalleryImages,
                        decodeGalleryPhoto = decodeGalleryPhoto,
                        buildGalleryPreview = buildGalleryPreview,
                        partnerPhotoPicker = partnerPhotoPicker,
                        alarmsChanged = alarmsChanged,
                        alarmMonitor = alarmMonitor,
                        alarmControls = alarmControls,
                        alarmTonePicker = alarmTonePicker,
                        alarmTimePicker = alarmTimePicker,
                        pickLoreDocument = pickLoreDocument,
                        extractLorePdf = extractLorePdf,
                        openImport = { importOpen = true },
                        importRevision = importRevision,
                        decodePhoto = decodePhoto,
                        photoPicker = photoPicker,
                    )
                }
                if (importOpen || externalBackup != null) {
                    ImportBackupDialog(
                        backupImporter,
                        pickBackupFile,
                        externalBackup,
                        dismiss = {
                            importOpen = false
                            onExternalBackupClosed()
                        },
                    ) { result ->
                        importRevision++
                        result.importedProfile?.let {
                            profile = it
                            theme = it.theme
                        }
                    }
                }
            }
        }
    }
}

private fun teraTypography(heading: FontFamily, body: FontFamily): Typography {
    val base = Typography(defaultFontFamily = body)
    return base.copy(
        h4 = base.h4.copy(fontFamily = heading, fontWeight = FontWeight.Medium),
        h5 = base.h5.copy(fontFamily = heading, fontWeight = FontWeight.Medium),
        h6 = base.h6.copy(fontFamily = heading, fontWeight = FontWeight.Medium),
    )
}

private fun AppTheme.colors(mode: ColorMode): Colors = when (mode) {
    ColorMode.Light -> lightPalette()
    ColorMode.Dark -> darkPalette()
}

private fun AppTheme.darkPalette() = when (this) {
    AppTheme.roseQuartz -> darkColors(
        primary = Color(0xFFFFB5CB), secondary = Color(0xFFE3C4FF),
        background = Color(0xFF21151D), surface = Color(0xFF34232F),
        onPrimary = Color(0xFF412135), onBackground = Color(0xFFFCEAF0), onSurface = Color(0xFFFCEAF0),
        error = Color(0xFFFFB4AC), onError = Color(0xFF561D21),
    )
    AppTheme.sapphireMist -> darkColors(
        primary = Color(0xFFACCFFF), secondary = Color(0xFFADDBCA),
        background = Color(0xFF121A29), surface = Color(0xFF202E44),
        onPrimary = Color(0xFF162C4C), onBackground = Color(0xFFEAF2FF), onSurface = Color(0xFFEAF2FF),
        error = Color(0xFFFFB4AC), onError = Color(0xFF561D21),
    )
}

private fun AppTheme.lightPalette() = when (this) {
    AppTheme.roseQuartz -> lightColors(
        primary = Color(0xFFE8A0B0), secondary = Color(0xFFC9B1FF), onPrimary = Color(0xFF4A3F4D),
        background = Color(0xFFFDF6F0), surface = Color(0xFFFFF0F3),
        onBackground = Color(0xFF4A3F4D), onSurface = Color(0xFF4A3F4D),
    )
    AppTheme.sapphireMist -> lightColors(
        primary = Color(0xFFA0B8D8), secondary = Color(0xFFB4D4C8), onPrimary = Color(0xFF3A3F4D),
        background = Color(0xFFF0F4F8), surface = Color(0xFFE8F0F8),
        onBackground = Color(0xFF3A3F4D), onSurface = Color(0xFF3A3F4D),
    )
}

private fun AppTheme.buttonColor() = when (this) {
    AppTheme.roseQuartz -> Color(0xFFF4C2D0)
    AppTheme.sapphireMist -> Color(0xFFC2D4E8)
}

private val usernamePattern = Regex("[a-zA-Z0-9_ -]{2,30}")
private val genderOptions = listOf(
    "Unspecified", "Female", "Male", "Non-binary", "Genderfluid", "Agender", "Prefer not to say", "Custom",
)

@Composable
private fun Onboarding(
    theme: AppTheme,
    changeTheme: (AppTheme) -> Unit,
    material: TeraMaterial,
    openImport: () -> Unit,
    finish: (UserProfile) -> Unit,
) {
    var username by rememberSaveable { mutableStateOf("") }
    var age by rememberSaveable { mutableStateOf("") }
    var gender by rememberSaveable { mutableStateOf(genderOptions.first()) }
    var customGender by rememberSaveable { mutableStateOf("") }
    var pronouns by rememberSaveable { mutableStateOf("") }
    var sharing by rememberSaveable { mutableStateOf(SharingMode.partial) }
    var attempted by rememberSaveable { mutableStateOf(false) }
    var saveError by remember { mutableStateOf(false) }

    val finishInteraction = remember { MutableInteractionSource() }
    val finishFocused by finishInteraction.collectIsFocusedAsState()
    val validName = usernamePattern.matches(username.trim())
    val parsedAge = age.trim().toIntOrNull()
    val validAge = age.isBlank() || (parsedAge != null && parsedAge in 13..120)
    val validGender = gender != "Custom" || customGender.trim().length in 1..30

    BoxWithConstraints(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        val fieldShape = RoundedCornerShape(if (maxWidth >= 304.dp) 12.dp else 4.dp)
        val finishShape = RoundedCornerShape(if (maxWidth >= 224.dp) 14.dp else 4.dp)
        val usesGlass = material == TeraMaterial.Glassmorphism
        val actionModifier = Modifier.defaultMinSize(minWidth = 160.dp, minHeight = 52.dp)
        Column(
            Modifier.widthIn(max = 560.dp).fillMaxWidth()
                .verticalScroll(rememberScrollState()).padding(32.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text("You", style = MaterialTheme.typography.h4)
            Text("Set up your local Tera profile.")
            TextButton(onClick = openImport, modifier = Modifier.heightIn(min = 48.dp)) {
                Text("Import Tera backup")
            }
            ProfileField("Username *", username, { username = it }, fieldShape,
                "Use 2–30 letters, numbers, spaces, hyphens, or underscores.".takeIf { attempted && !validName })
            ProfileField("Age (optional)", age, { age = it }, fieldShape,
                "Enter an age between 13 and 120.".takeIf { attempted && !validAge }, KeyboardType.Number)
            Choice("Gender", gender, genderOptions, { it }, { gender = it })
            if (gender == "Custom") {
                ProfileField("Custom gender", customGender, { customGender = it }, fieldShape,
                    "Enter 1–30 characters.".takeIf { attempted && !validGender })
            }
            ProfileField("Pronouns (optional)", pronouns, { pronouns = it }, fieldShape)
            Choice("Theme", theme, AppTheme.entries, { it.label }, changeTheme)
            Choice("Sharing", sharing, SharingMode.entries, { it.label }, { sharing = it })
            Text("How comfortable are you sharing fictional partners with others?")
            if (saveError) ProfileError("Could not save your profile. Check access to the local database and try again.")
            Button(
                onClick = {
                    attempted = true
                    if (validName && validAge && validGender) {
                        val resolvedGender = when (gender) {
                            genderOptions.first() -> null
                            "Custom" -> customGender.trim()
                            else -> gender
                        }
                        saveError = runCatching {
                            finish(UserProfile(
                                username = username.trim(), age = parsedAge, gender = resolvedGender,
                                pronouns = pronouns.trim().ifEmpty { null }, theme = theme, sharingMode = sharing,
                            ))
                        }.isFailure
                    }
                },
                modifier = when {
                    usesGlass -> actionModifier.liquidGlass(finishShape, theme, !MaterialTheme.colors.isLight, finishFocused)
                    finishFocused -> actionModifier.border(3.dp, MaterialTheme.colors.onSurface, finishShape)
                    else -> actionModifier
                },
                interactionSource = finishInteraction,
                shape = finishShape,
                elevation = if (usesGlass) null else ButtonDefaults.elevation(),
                colors = ButtonDefaults.buttonColors(
                    backgroundColor = when {
                        usesGlass -> Color.Transparent
                        MaterialTheme.colors.isLight -> theme.buttonColor()
                        else -> MaterialTheme.colors.primary
                    },
                    contentColor = if (usesGlass) MaterialTheme.colors.onSurface else MaterialTheme.colors.onPrimary,
                ),
            ) {
                Text("Finish")
            }
        }
    }
}

@Composable
internal fun ProfileField(
    label: String,
    value: String,
    change: (String) -> Unit,
    shape: RoundedCornerShape,
    error: String? = null,
    keyboardType: KeyboardType = KeyboardType.Text,
    singleLine: Boolean = true,
) {
    OutlinedTextField(
        value, change, Modifier.fillMaxWidth().heightIn(min = 56.dp),
        label = { Text(label) },
        singleLine = singleLine,
        minLines = if (singleLine) 1 else 3,
        isError = error != null,
        shape = shape,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        colors = TextFieldDefaults.outlinedTextFieldColors(
            textColor = MaterialTheme.colors.onSurface,
            backgroundColor = MaterialTheme.colors.surface,
            focusedBorderColor = MaterialTheme.colors.onSurface,
            unfocusedBorderColor = MaterialTheme.colors.onSurface.copy(alpha = 0.75f),
            focusedLabelColor = MaterialTheme.colors.onSurface,
            unfocusedLabelColor = MaterialTheme.colors.onSurface,
            cursorColor = MaterialTheme.colors.onSurface,
        ),
    )
    if (error != null) ProfileError(error)
}

@Composable
internal fun ProfileError(message: String) {
    Text(
        text = message,
        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite },
        color = MaterialTheme.colors.error,
    )
}

@Composable
internal fun <T> Choice(
    label: String,
    selected: T,
    options: List<T>,
    text: (T) -> String,
    change: (T) -> Unit,
) {
    var expanded by remember { mutableStateOf(false) }
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    val colors = MaterialTheme.colors
    Box {
        OutlinedButton(
            onClick = { expanded = true },
            modifier = Modifier.heightIn(min = 48.dp),
            shape = RoundedCornerShape(4.dp),
            interactionSource = interaction,
            border = BorderStroke(if (focused) 3.dp else 1.dp, colors.onSurface),
            colors = ButtonDefaults.outlinedButtonColors(
                backgroundColor = colors.surface,
                contentColor = colors.onSurface,
            ),
        ) {
            Text("$label · ${text(selected)} ▾")
        }
        DropdownMenu(expanded, onDismissRequest = { expanded = false }) {
            options.forEach { option ->
                DropdownMenuItem(onClick = {
                    expanded = false
                    change(option)
                }) { Text(text(option)) }
            }
        }
    }
}

private enum class DashboardTab(val label: String) {
    Home("Home"),
    Partners("Partner"),
    Chat("Chat"),
    Lore("Lore"),
    Profile("Profile"),
}

@Composable
private fun Dashboard(
    profile: UserProfile,
    theme: AppTheme,
    mode: ColorMode,
    material: TeraMaterial,
    selectTheme: (AppTheme) -> Unit,
    selectMode: (ColorMode) -> Unit,
    selectMaterial: (TeraMaterial) -> Unit,
    handleBack: @Composable (Boolean, () -> Unit) -> Unit,
    onUpdate: (UserProfile) -> Unit,
    partners: PartnerStore,
    lore: LoreStore,
    worlds: WorldStore,
    alarms: AlarmStore,
    chats: ChatStore,
    galleries: GalleryStore,
    pickGalleryImages: @Composable ((List<() -> GalleryPng>) -> Unit) -> () -> Unit,
    decodeGalleryPhoto: (ByteArray) -> ImageBitmap?,
    buildGalleryPreview: (ByteArray) -> ByteArray,
    partnerPhotoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    alarmsChanged: () -> Unit = {},
    alarmMonitor: @Composable (String) -> Unit = {},
    alarmControls: @Composable (String) -> Unit = {},
    alarmTonePicker: @Composable (String, (String) -> Unit) -> Unit = { _, _ -> },
    alarmTimePicker: @Composable (LocalTime, (LocalTime) -> Unit) -> Unit = { time, select -> AlarmTimeFields(time, select) },
    pickLoreDocument: @Composable ((LoreDocumentSource) -> Unit) -> () -> Unit,
    extractLorePdf: (ByteArray) -> List<LorePdfPage>,
    openImport: () -> Unit,
    importRevision: Int,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    photoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
) {
    alarmMonitor(profile.uuid)
    var tab by rememberSaveable { mutableStateOf(DashboardTab.Home) }
    val chatScope = rememberCoroutineScope()
    val chatSession = remember(chatScope, profile.uuid) { ChatSession(chatScope) }
    val unreadChats by produceState(0, profile.uuid, chatSession.revision) {
        value = withContext(Dispatchers.IO) { chats.unread(profile.uuid) }
    }
    var chatPartner by rememberSaveable { mutableStateOf<String?>(null) }
    var chatProvidersOpen by rememberSaveable { mutableStateOf(false) }
    var alarmsOpen by rememberSaveable { mutableStateOf(false) }
    var settingsOpen by rememberSaveable { mutableStateOf(false) }
    var editing by rememberSaveable { mutableStateOf(false) }
    var addingPartner by rememberSaveable { mutableStateOf(false) }
    var galleryOpen by rememberSaveable { mutableStateOf(false) }
    var partnerProgressOpen by rememberSaveable { mutableStateOf(false) }
    var browsedPartners by rememberSaveable { mutableStateOf(arrayListOf<String>()) }
    var editingPartner by rememberSaveable { mutableStateOf(false) }
    var selectedPartner by rememberSaveable { mutableStateOf<String?>(null) }
    var confirmingDelete by rememberSaveable { mutableStateOf(false) }
    var requestedWorld by rememberSaveable { mutableStateOf<String?>(null) }
    var requestedLore by rememberSaveable { mutableStateOf<String?>(null) }
    var returnToWorld by rememberSaveable { mutableStateOf<String?>(null) }
    val inPartnerPage = tab == DashboardTab.Partners && (addingPartner || selectedPartner != null)
    val allPartnerIds by produceState(emptyList<String>(), profile.uuid, inPartnerPage, importRevision, editingPartner) {
        if (inPartnerPage && !editingPartner) {
            value = withContext(Dispatchers.IO) {
                runCatching { partners.list(profile.uuid).map { it.id } }.getOrDefault(emptyList())
            }
        }
    }
    val browseIds = remember(browsedPartners, allPartnerIds, selectedPartner) {
        if (selectedPartner in browsedPartners) browsedPartners else allPartnerIds
    }
    val previousPartner = selectedPartner?.let { adjacentPartner(browseIds, it, -1) }
    val nextPartner = selectedPartner?.let { adjacentPartner(browseIds, it, 1) }
    val canBrowse = inPartnerPage && !editingPartner && !partnerProgressOpen && !galleryOpen &&
        !confirmingDelete && previousPartner != null && nextPartner != null
    val goToPartnerHub = {
        partnerProgressOpen = false
        galleryOpen = false
        browsedPartners = arrayListOf()
        addingPartner = false
        editingPartner = false
        selectedPartner = null
        returnToWorld = null
    }
    val openPartner: (String) -> Unit = {
        partnerProgressOpen = false
        galleryOpen = false
        addingPartner = false
        editingPartner = false
        selectedPartner = it
    }
    val openPartnerChats: (String) -> Unit = { id ->
        chatPartner = id
        chatProvidersOpen = false
        goToPartnerHub()
        tab = DashboardTab.Chat
    }
    val openWorld: (String) -> Unit = { id ->
        goToPartnerHub()
        requestedWorld = id
        requestedLore = null
        tab = DashboardTab.Lore
    }
    val leavePartnerPage = {
        val world = returnToWorld
        if (world == null) goToPartnerHub() else openWorld(world)
    }
    val addPartner = {
        tab = DashboardTab.Partners
        selectedPartner = null
        addingPartner = true
    }

    if (alarmsOpen) {
        AlarmScreen(
            profile.uuid, alarms, partners, alarmsChanged,
            controls = { alarmControls(profile.uuid) },
            tonePicker = alarmTonePicker,
            timePicker = alarmTimePicker,
            handleBack = handleBack,
            close = { alarmsOpen = false },
        )
        return
    }

    handleBack(tab != DashboardTab.Home) {
        when {
            editingPartner -> editingPartner = false
            galleryOpen -> galleryOpen = false
            partnerProgressOpen -> partnerProgressOpen = false
            inPartnerPage -> leavePartnerPage()
            settingsOpen -> settingsOpen = false
            editing -> editing = false
            else -> tab = DashboardTab.Home
        }
    }
    Scaffold(
        topBar = {
            if (tab != DashboardTab.Chat) Row(
                Modifier.fillMaxWidth().padding(horizontal = if (inPartnerPage) 12.dp else 24.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(if (inPartnerPage) 6.dp else 12.dp),
            ) {
                if (settingsOpen) {
                    PartnerAction(BackIcon, "Back to profile", onClick = { settingsOpen = false })
                }
                if (inPartnerPage) {
                    PartnerAction(
                        BackIcon,
                        if (editingPartner || partnerProgressOpen || galleryOpen) "Back to partner profile" else "Back to partners",
                        onClick = {
                            when {
                                editingPartner -> editingPartner = false
                                galleryOpen -> galleryOpen = false
                                partnerProgressOpen -> partnerProgressOpen = false
                                else -> leavePartnerPage()
                            }
                        },
                    )
                }
                if (!inPartnerPage || addingPartner || editingPartner || partnerProgressOpen || galleryOpen) {
                    Text(
                        when {
                            tab == DashboardTab.Home -> "Tera"
                            addingPartner -> "Add partner"
                            editingPartner -> "Edit partner"
                            partnerProgressOpen -> "Progress"
                            galleryOpen -> "Gallery"
                            settingsOpen -> "Settings"
                            tab == DashboardTab.Partners -> "Partners"
                            else -> tab.label
                        },
                        style = MaterialTheme.typography.h4,
                        modifier = Modifier.weight(1f),
                    )
                }
                if (inPartnerPage && !addingPartner && !editingPartner && !partnerProgressOpen && !galleryOpen) {
                    Spacer(Modifier.weight(1f))
                    PartnerAction(TrophyIcon, "Partner progress", onClick = { partnerProgressOpen = true })
                    selectedPartner?.let { id -> StarPartnerAction(partners, profile.uuid, id) }
                    PartnerAction(EditIcon, "Edit partner", onClick = { editingPartner = true })
                    PartnerAction(
                        DeleteIcon,
                        "Delete partner",
                        tint = MaterialTheme.colors.error,
                        onClick = { confirmingDelete = true },
                    )
                }
                if (tab == DashboardTab.Profile && !settingsOpen && !editing) {
                    IconButton(onClick = { settingsOpen = true }) {
                        Icon(SettingsIcon, contentDescription = "Settings")
                    }
                }
            }
        },
        bottomBar = {
            DashboardNavigation(tab, { destination ->
                if (destination != tab) {
                    tab = destination
                    chatPartner = null
                    chatProvidersOpen = false
                    settingsOpen = false
                    editing = false
                    requestedWorld = null
                    requestedLore = null
                    goToPartnerHub()
                }
            }, theme, material, unreadChats)
        },
    ) { padding ->
        key(tab, settingsOpen, addingPartner, selectedPartner, editingPartner, partnerProgressOpen, galleryOpen) {
            if (tab == DashboardTab.Chat) {
                ChatScreen(profile.uuid, profile.username, chats, partners, chatSession, decodePhoto, handleBack,
                    Modifier.padding(padding).fillMaxSize().imePadding(),
                    requestedPartner = chatPartner, clearPartner = { chatPartner = null },
                    showProviders = chatProvidersOpen)
            } else if (tab == DashboardTab.Lore) {
                LoreScreen(
                    lore, worlds, partners, profile.uuid, requestedWorld, requestedLore,
                    openPartner = { partnerId, worldId ->
                        returnToWorld = worldId
                        tab = DashboardTab.Partners
                        openPartner(partnerId)
                    },
                    pickDocument = pickLoreDocument,
                    extractPdf = extractLorePdf,
                    decodePhoto = decodePhoto,
                    photoPicker = photoPicker,
                    handleBack = handleBack,
                    modifier = Modifier.padding(padding).fillMaxSize(),
                )
            } else if (tab == DashboardTab.Partners && galleryOpen && selectedPartner != null) {
                PartnerGallery(profile.uuid, checkNotNull(selectedPartner), partners, galleries, pickGalleryImages,
                    decodeGalleryPhoto, buildGalleryPreview, handleBack, Modifier.padding(padding).fillMaxSize())
            } else if (tab == DashboardTab.Partners && !inPartnerPage) {
                key(importRevision) {
                    PartnerHub(partners, profile.uuid, addPartner, { id, visibleIds ->
                        browsedPartners = ArrayList(visibleIds)
                        openPartner(id)
                    }, decodePhoto, Modifier.padding(padding))
                }
            } else {
                val swipe = if (canBrowse) Modifier.pointerInput(previousPartner, nextPartner) {
                    var distance = 0f
                    detectHorizontalDragGestures(
                        onDragStart = { distance = 0f },
                        onDragEnd = {
                            val threshold = 56.dp.toPx()
                            when {
                                distance <= -threshold -> nextPartner?.let(openPartner)
                                distance >= threshold -> previousPartner?.let(openPartner)
                            }
                        },
                    ) { _, delta -> distance += delta }
                } else Modifier
                Column(
                    Modifier.padding(padding).fillMaxSize().then(swipe)
                        .verticalScroll(rememberScrollState()).padding(24.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    when {
                        tab == DashboardTab.Home -> key(importRevision) {
                            HomeGreeting(profile.username)
                            HomeContent(profile, partners, decodePhoto) { id ->
                                tab = DashboardTab.Partners
                                openPartner(id)
                            }
                            OutlinedButton(
                                onClick = { alarmsOpen = true },
                                shape = CircleShape,
                                modifier = Modifier.heightIn(min = 48.dp),
                            ) { Text("Manage alarms") }
                            UpcomingHomeAlarms(alarms, profile.uuid)
                        }
                        tab == DashboardTab.Partners -> {
                            val id = selectedPartner
                            when {
                                addingPartner -> PartnerEditor(partners, profile.uuid, decodePhoto, partnerPhotoPicker, openPartner)
                                id != null && partnerProgressOpen -> PartnerProgress(
                                    profile.uuid, id, partners, chats, lore, worlds, alarms,
                                    editAnniversary = {
                                        partnerProgressOpen = false
                                        editingPartner = true
                                    },
                                    openChats = { openPartnerChats(id) },
                                )
                                id != null -> {
                                    if (canBrowse) {
                                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                            TextButton(onClick = { previousPartner?.let(openPartner) }) {
                                                Text("‹ Previous")
                                            }
                                            TextButton(onClick = { nextPartner?.let(openPartner) }) {
                                                Text("Next ›")
                                            }
                                        }
                                    }
                                    PartnerDetail(
                                        partners, profile.uuid, id, theme, decodePhoto, editingPartner,
                                        photoPicker = partnerPhotoPicker, open = openPartner,
                                        worlds = worlds, openWorld = openWorld,
                                        lore = lore,
                                        openChats = { openPartnerChats(id) },
                                        openGallery = { galleryOpen = true },
                                        openLore = { entryId ->
                                            goToPartnerHub()
                                            requestedWorld = null
                                            requestedLore = entryId
                                            tab = DashboardTab.Lore
                                        },
                                    )
                                }
                            }
                        }
                        settingsOpen -> {
                            Text("Appearance", style = MaterialTheme.typography.h5)
                            Choice("Mode", mode, ColorMode.entries, { it.label }, selectMode)
                            Choice("Palette", theme, AppTheme.entries, { it.label }, selectTheme)
                            Choice("Material", material, TeraMaterial.entries, { it.label }, selectMaterial)
                            Spacer(Modifier.height(8.dp))
                            Text("Chat", style = MaterialTheme.typography.h5)
                            OutlinedButton(onClick = {
                                chatPartner = null
                                settingsOpen = false
                                chatProvidersOpen = true
                                tab = DashboardTab.Chat
                            }, modifier = Modifier.heightIn(min = 48.dp)) {
                                Text("AI providers")
                            }
                            Spacer(Modifier.height(8.dp))
                            Text("Backup & restore", style = MaterialTheme.typography.h5)
                            OutlinedButton(onClick = openImport, modifier = Modifier.heightIn(min = 48.dp)) {
                                Text("Import Tera backup")
                            }
                        }
                        editing -> EditProfile(profile, decodePhoto, photoPicker, { editing = false }) {
                            onUpdate(it)
                            editing = false
                        }
                        else -> ViewProfile(profile, theme, decodePhoto) { editing = true }
                    }
                }
            }
        }
    }
    val deletingPartner = selectedPartner
    if (confirmingDelete && deletingPartner != null) {
        DeletePartnerDialog(
            store = partners,
            userUuid = profile.uuid,
            id = deletingPartner,
            dismiss = { confirmingDelete = false },
            deleted = {
                confirmingDelete = false
                leavePartnerPage()
            },
        )
    }
}

@Composable
internal fun PartnerAction(
    icon: ImageVector,
    label: String,
    tint: Color = MaterialTheme.colors.onSurface,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    val colors = MaterialTheme.colors
    val interaction = remember { MutableInteractionSource() }
    val focused by interaction.collectIsFocusedAsState()
    IconButton(
        onClick = onClick,
        enabled = enabled,
        interactionSource = interaction,
        modifier = Modifier.size(48.dp).clip(CircleShape)
            .background(colors.surface)
            .border(
                if (focused) 2.dp else 1.dp,
                if (focused) tint else colors.onSurface.copy(alpha = 0.32f),
                CircleShape,
            ),
    ) {
        Icon(icon, contentDescription = label, tint = tint)
    }
}

@Composable
private fun DeletePartnerDialog(
    store: PartnerStore,
    userUuid: String,
    id: String,
    dismiss: () -> Unit,
    deleted: () -> Unit,
) {
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = { if (!busy) dismiss() },
        title = { Text("Delete partner?") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("This permanently removes this partner’s profile and photo from Tera.")
                if (failed) ProfileError("Could not delete this partner. Try again.")
            }
        },
        confirmButton = {
            TextButton(
                enabled = !busy,
                colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colors.error),
                onClick = {
                    busy = true
                    failed = false
                    scope.launch {
                        val result = withContext(Dispatchers.IO) { runCatching { store.delete(userUuid, id) } }
                        busy = false
                        if (result.isSuccess) deleted() else failed = true
                    }
                },
            ) { Text(if (busy) "Deleting…" else "Delete partner") }
        },
        dismissButton = {
            TextButton(onClick = dismiss, enabled = !busy) { Text("Cancel") }
        },
    )
}

@Composable
private fun EditProfile(
    profile: UserProfile,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    photoPicker: @Composable ((Result<ByteArray>) -> Unit) -> () -> Unit,
    cancel: () -> Unit,
    save: (UserProfile) -> Unit,
) {
    var username by rememberSaveable { mutableStateOf(profile.username) }
    var age by rememberSaveable { mutableStateOf(profile.age?.toString().orEmpty()) }
    var gender by rememberSaveable { mutableStateOf(profile.gender.orEmpty()) }
    var pronouns by rememberSaveable { mutableStateOf(profile.pronouns.orEmpty()) }
    var sharing by rememberSaveable { mutableStateOf(profile.sharingMode) }
    var avatar by rememberSaveable { mutableStateOf(profile.avatar) }
    var attempted by rememberSaveable { mutableStateOf(false) }
    var photoError by remember { mutableStateOf(false) }
    var saveError by remember { mutableStateOf(false) }
    val choosePhoto = photoPicker { result ->
        photoError = result.isFailure
        result.onSuccess { avatar = it }
    }

    val validName = usernamePattern.matches(username.trim())
    val parsedAge = age.trim().toIntOrNull()
    val validAge = age.isBlank() || parsedAge in 13..120
    val validGender = gender.trim().length <= 30
    val fieldShape = RoundedCornerShape(12.dp)
    ProfileAvatar(username, avatar, decodePhoto)
    @OptIn(ExperimentalLayoutApi::class)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        OutlinedButton(onClick = choosePhoto, modifier = Modifier.heightIn(min = 48.dp)) {
            Text(if (avatar == null) "Add photo" else "Change photo")
        }
        if (avatar != null) {
            TextButton(onClick = {
                avatar = null
                photoError = false
            }, modifier = Modifier.heightIn(min = 48.dp)) { Text("Remove photo") }
        }
    }
    if (photoError) ProfileError("Could not open that photo. Choose another image.")

    ProfileField("Username *", username, { username = it }, fieldShape,
        "Use 2–30 letters, numbers, spaces, hyphens, or underscores.".takeIf { attempted && !validName })
    ProfileField("Age (optional)", age, { age = it }, fieldShape,
        "Enter an age between 13 and 120.".takeIf { attempted && !validAge }, KeyboardType.Number)
    ProfileField("Gender (optional)", gender, { gender = it }, fieldShape,
        "Use no more than 30 characters.".takeIf { attempted && !validGender })
    ProfileField("Pronouns (optional)", pronouns, { pronouns = it }, fieldShape)
    Choice("Sharing", sharing, SharingMode.entries, { it.label }, { sharing = it })
    if (saveError) ProfileError("Could not save your profile. Try again.")

    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Button(onClick = {
            attempted = true
            if (validName && validAge && validGender) {
                saveError = runCatching {
                    save(profile.copy(
                        username = username.trim(),
                        age = parsedAge,
                        gender = gender.trim().ifEmpty { null },
                        pronouns = pronouns.trim().ifEmpty { null },
                        sharingMode = sharing,
                        avatar = avatar,
                    ))
                }.isFailure
            }
        }, modifier = Modifier.heightIn(min = 48.dp)) { Text("Save") }
        TextButton(onClick = cancel, modifier = Modifier.heightIn(min = 48.dp)) { Text("Cancel") }
    }
}

@Composable
private fun ViewProfile(
    profile: UserProfile,
    theme: AppTheme,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    edit: () -> Unit,
) {
    val appearance = rememberPortraitAppearance(profile.avatar, theme, MaterialTheme.colors.isLight, decodePhoto)
    val colors = appearance.colors
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Color(colors.canvas)).padding(8.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        PortraitHero(profile.username, appearance)
        Text(
            profile.username,
            style = MaterialTheme.typography.h4,
            color = Color(colors.ink),
            modifier = Modifier.align(Alignment.CenterHorizontally),
        )
        OutlinedButton(
            onClick = edit,
            modifier = Modifier.align(Alignment.CenterHorizontally).heightIn(min = 48.dp),
            colors = ButtonDefaults.outlinedButtonColors(
                backgroundColor = Color(colors.badge),
                contentColor = Color(colors.accent),
            ),
            border = BorderStroke(1.dp, Color(colors.accent)),
        ) { Text("Edit profile") }
        Surface(
            modifier = Modifier.fillMaxWidth(),
            color = Color(colors.panel),
            contentColor = Color(colors.ink),
            shape = RoundedCornerShape(18.dp),
        ) {
            Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                profile.age?.let { ProfileDetail("Age", it.toString(), Color(colors.label)) }
                profile.gender?.let { ProfileDetail("Gender", it, Color(colors.label)) }
                profile.pronouns?.let { ProfileDetail("Pronouns", it, Color(colors.label)) }
                ProfileDetail("Sharing", profile.sharingMode.label, Color(colors.label))
            }
        }
    }
}

@Composable
internal fun ProfileAvatar(
    username: String,
    avatar: ByteArray?,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    size: Dp = 88.dp,
    rim: Color = MaterialTheme.colors.onSurface.copy(alpha = 0.65f),
) {
    val bitmap = remember(avatar) { avatar?.let { runCatching { decodePhoto(it) }.getOrNull() } }
    AvatarImage(username, bitmap, size, rim)
}

@Composable
internal fun AvatarImage(username: String, bitmap: ImageBitmap?, size: Dp, rim: Color) {
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Box(
            Modifier.size(size).clip(CircleShape).background(MaterialTheme.colors.surface)
                .border(1.dp, rim, CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (bitmap != null) {
                Image(bitmap, contentDescription = "Profile photo", Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            } else {
                val initial = username.trim().firstOrNull()?.uppercase().orEmpty()
                if (initial.isEmpty()) Icon(ProfileIcon, contentDescription = null)
                else Text(initial, style = MaterialTheme.typography.h4)
            }
        }
    }
}

@Composable
private fun DashboardNavigation(
    active: DashboardTab,
    onSelect: (DashboardTab) -> Unit,
    theme: AppTheme,
    material: TeraMaterial,
    unreadChats: Int,
) {
    val colors = MaterialTheme.colors
    val shape = RoundedCornerShape(32.dp)
    val frame = if (material == TeraMaterial.Glassmorphism) {
        Modifier.liquidGlass(shape, theme, !colors.isLight)
    } else {
        Modifier.background(colors.surface, shape).border(1.dp, colors.primary, shape)
    }
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
            .then(frame).padding(4.dp).selectableGroup(),
    ) {
        for (tab in DashboardTab.entries) {
            val selected = tab == active
            val interaction = remember { MutableInteractionSource() }
            val focused by interaction.collectIsFocusedAsState()
            val tabShape = RoundedCornerShape(28.dp)
            val focusRing = if (focused) Modifier.border(2.dp, colors.onSurface, tabShape) else Modifier
            val tint = when {
                selected -> theme.liquidGlassTint(!colors.isLight)
                else -> colors.onSurface
            }
            Column(
                Modifier.weight(1f).clip(tabShape)
                    .background(if (selected) colors.surface else Color.Transparent)
                    .then(focusRing)
                    .selectable(
                        selected = selected,
                        role = Role.Tab,
                        interactionSource = interaction,
                        indication = ripple(),
                        onClick = { onSelect(tab) },
                    )
                    .heightIn(min = 56.dp).padding(horizontal = 4.dp, vertical = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                val unread = tab == DashboardTab.Chat && unreadChats > 0
                BadgedBox(badge = {
                    if (unread) Badge(Modifier.semantics { stateDescription = "$unreadChats unread messages" }) {
                        Text(if (unreadChats > 99) "99+" else unreadChats.toString())
                    }
                }) {
                    Icon(
                        when (tab) {
                            DashboardTab.Home -> HomeIcon
                            DashboardTab.Partners -> PartnersIcon
                            DashboardTab.Chat -> ChatIcon
                            DashboardTab.Lore -> LoreIcon
                            DashboardTab.Profile -> ProfileIcon
                        },
                        contentDescription = null,
                        tint = tint,
                    )
                }
                Text(
                    tab.label,
                    color = tint,
                    style = MaterialTheme.typography.caption,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                )
            }
        }
    }
}

@Composable
internal fun ProfileDetail(label: String, value: String, labelColor: Color = LocalContentColor.current) {
    Column {
        Text(label, style = MaterialTheme.typography.subtitle2, color = labelColor)
        Text(value, style = MaterialTheme.typography.body1)
    }
}

@Composable
private fun StarPartnerAction(store: PartnerStore, owner: String, id: String) {
    val current by produceState<Result<Boolean>?>(null, id) {
        value = withContext(Dispatchers.IO) { runCatching { store.starred(owner) == id } }
    }
    var updatedStar by remember(id) { mutableStateOf<Boolean?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val starred = updatedStar ?: current?.getOrNull() ?: false
    PartnerAction(
        if (starred) StarredIcon else StarIcon,
        if (starred) "Remove from Home" else "Star for Home",
        tint = if (starred) MaterialTheme.colors.onSurface else MaterialTheme.colors.onBackground,
        enabled = current != null && !busy,
        onClick = {
            busy = true
            scope.launch {
                val result = withContext(Dispatchers.IO) { runCatching { store.setStarred(owner, id, !starred) } }
                busy = false
                if (result.isSuccess) updatedStar = !starred else failed = true
            }
        },
    )
    if (failed) {
        AlertDialog(
            onDismissRequest = { failed = false },
            title = { Text("Could not update your starred partner.") },
            confirmButton = { TextButton(onClick = { failed = false }) { Text("OK") } },
        )
    }
}

@Composable
private fun HomeGreeting(username: String) {
    val hour by produceState(LocalTime.now().hour) {
        while (true) {
            value = LocalTime.now().hour
            delay(30_000)
        }
    }
    val greeting = when (hour) {
        in 5..11 -> "Good morning"
        in 12..16 -> "Good afternoon"
        in 17..20 -> "Good evening"
        else -> "Good night"
    }
    Text("$greeting, $username.", style = MaterialTheme.typography.h4)
}

@OptIn(ExperimentalMaterialApi::class)
@Composable
private fun HomeContent(
    profile: UserProfile,
    partners: PartnerStore,
    decodePhoto: (ByteArray) -> ImageBitmap?,
    open: (String) -> Unit,
) {
    val result by produceState<Result<Partner?>?>(null, profile.uuid) {
        value = withContext(Dispatchers.IO) {
            runCatching { partners.starred(profile.uuid)?.let { partners.load(profile.uuid, it) } }
        }
    }
    val ready = result
    val partner = ready?.getOrNull()
    when {
        ready == null -> Unit
        ready.isFailure -> ProfileError("Could not load your starred partner.")
        partner == null -> Text("Star a partner to show them here.")
        else -> {
            val colors = MaterialTheme.colors
            Card(
                onClick = { open(partner.id) },
                modifier = Modifier.fillMaxWidth(),
                backgroundColor = colors.surface,
                shape = RoundedCornerShape(20.dp),
                border = BorderStroke(1.dp, colors.onSurface.copy(alpha = 0.28f)),
                elevation = 0.dp,
            ) {
                Column {
                    val portrait by produceState<ImageBitmap?>(null, partner.id, partner.avatar) {
                        value = withContext(Dispatchers.IO) {
                            partner.avatar?.let { runCatching { decodePhoto(it) }.getOrNull() }
                        }
                    }
                    portrait?.let { bitmap ->
                        val painter = remember(bitmap) { BitmapPainter(bitmap, filterQuality = FilterQuality.High) }
                        Image(painter, null, Modifier.fillMaxWidth().height(200.dp), contentScale = ContentScale.Crop)
                    }
                    Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(partner.title, style = MaterialTheme.typography.h5)
                        Text(partner.relationshipTitle, style = MaterialTheme.typography.body2)
                    }
                }
            }
        }
    }
}
