package tera

import androidx.compose.runtime.Composable
import java.awt.EventQueue
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.Path
import java.sql.Connection
import java.sql.DriverManager
import java.sql.ResultSet
import javax.swing.JFileChooser
import javax.swing.filechooser.FileNameExtensionFilter
import tera.backup.*
import tera.partners.createPartnersTable

class DesktopBackupImporter(private val livePath: Path) : BackupImporter {
    private fun openSource(path: Path): ImportDatabase =
        JdbcImportDatabase(DriverManager.getConnection("jdbc:sqlite:${path.toUri()}?mode=ro"))

    override fun prepare(open: () -> InputStream): PreparedBackup =
        prepareBackup(livePath.toAbsolutePath().parent.resolve("imports"), open, ::openSource)

    override fun apply(backup: PreparedBackup): ImportResult =
        DriverManager.getConnection("jdbc:sqlite:$livePath").use { connection ->
            connection.createStatement().use { it.execute("PRAGMA foreign_keys = ON") }
            connection.autoCommit = false
            connection.createStatement().use { statement ->
                statement.executeUpdate(createDesktopProfilesTable)
                statement.executeUpdate(createPartnersTable)
            }
            val result = openSource(backup.path).use {
                importBackup(it, JdbcImportDatabase(connection))
            }
            connection.commit()
            result
        }
}

internal class JdbcImportDatabase(private val database: Connection) : ImportDatabase {
    override fun query(sql: String, args: List<String>, read: (ImportRow) -> Unit) {
        database.prepareStatement(sql).use { statement ->
            args.forEachIndexed { index, arg -> statement.setString(index + 1, arg) }
            statement.executeQuery().use { rows ->
                val row = JdbcImportRow(rows)
                while (rows.next()) read(row)
            }
        }
    }

    override fun insert(sql: String, values: List<Any?>): Boolean =
        database.prepareStatement(sql).use { statement ->
            values.forEachIndexed { index, value -> statement.setObject(index + 1, value) }
            statement.executeUpdate() == 1
        }

    override fun transaction(action: () -> Unit) {
        database.autoCommit = false
        try {
            action()
            database.commit()
        } catch (error: Throwable) {
            database.rollback()
            throw error
        } finally {
            database.autoCommit = true
        }
    }

    override fun close() = database.close()
}

private class JdbcImportRow(private val row: ResultSet) : ImportRow {
    override fun text(column: String): String? = row.getString(column)
    override fun number(column: String): Long? = row.getLong(column).let { if (row.wasNull()) null else it }
    override fun blob(column: String): ByteArray? = row.getBytes(column)
}

@Composable
fun rememberBackupPicker(onFile: (() -> InputStream) -> Unit): () -> Unit = {
    EventQueue.invokeLater {
        val chooser = JFileChooser().apply {
            fileFilter = FileNameExtensionFilter("Tera backups and SQLite databases", "trbz", "db", "sqlite", "sqlite3")
        }
        if (chooser.showOpenDialog(null) == JFileChooser.APPROVE_OPTION) {
            val path = chooser.selectedFile.toPath()
            onFile { Files.newInputStream(path) }
        }
    }
}
