package tera

import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.nio.file.attribute.AclEntry
import java.nio.file.attribute.AclEntryFlag
import java.nio.file.attribute.AclEntryPermission
import java.nio.file.attribute.AclEntryType
import java.nio.file.attribute.AclFileAttributeView
import java.nio.file.attribute.PosixFilePermissions
import java.security.MessageDigest
import java.util.Base64
import tera.chat.ChatSecrets

internal class DesktopChatSecrets(private val directory: Path) : ChatSecrets {
    private fun file(id: String): Path {
        val digest = MessageDigest.getInstance("SHA-256").digest(id.toByteArray())
        return directory.resolve(Base64.getUrlEncoder().withoutPadding().encodeToString(digest) + ".key")
    }

    override fun load(id: String): String? = file(id).takeIf(Files::exists)?.let(Files::readString)

    override fun save(id: String, key: String?) {
        val target = file(id)
        if (key.isNullOrEmpty()) {
            Files.deleteIfExists(target)
            return
        }
        Files.createDirectories(directory.parent)
        val posix = Files.getFileStore(directory.parent).supportsFileAttributeView("posix")
        val temporary = if (posix) {
            val directoryPermissions = PosixFilePermissions.fromString("rwx------")
            Files.createDirectories(directory, PosixFilePermissions.asFileAttribute(directoryPermissions))
            Files.setPosixFilePermissions(directory, directoryPermissions)
            Files.createTempFile(directory, "credential-", ".tmp",
                PosixFilePermissions.asFileAttribute(PosixFilePermissions.fromString("rw-------")))
        } else {
            Files.createDirectories(directory)
            val acl = Files.getFileAttributeView(directory, AclFileAttributeView::class.java)
                ?: error("This filesystem cannot protect the local API key.")
            acl.acl = listOf(
                AclEntry.newBuilder().setType(AclEntryType.ALLOW).setPrincipal(acl.owner)
                    .setFlags(AclEntryFlag.FILE_INHERIT, AclEntryFlag.DIRECTORY_INHERIT)
                    .setPermissions(*AclEntryPermission.values()).build(),
            )
            Files.createTempFile(directory, "credential-", ".tmp")
        }
        try {
            Files.writeString(temporary, key)
            Files.move(temporary, target, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
        } finally {
            Files.deleteIfExists(temporary)
        }
    }
}
