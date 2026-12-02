package tera.android

import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts.OpenDocument
import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalContext
import java.io.InputStream
import java.nio.file.Path
import tera.backup.*

class AndroidBackupImporter(private val context: Context) : BackupImporter {
    private fun openSource(path: Path): ImportDatabase = AndroidImportDatabase(
        SQLiteDatabase.openDatabase(path.toString(), null, SQLiteDatabase.OPEN_READONLY), true,
    )

    override fun prepare(open: () -> InputStream): PreparedBackup =
        prepareBackup(context.cacheDir.toPath(), open, ::openSource)

    override fun apply(backup: PreparedBackup): ImportResult =
        AndroidProfileStore(context).use { store ->
            val database = store.writableDatabase
            database.beginTransaction()
            try {
                val result = openSource(backup.path).use {
                    importBackup(it, AndroidImportDatabase(database, false))
                }
                database.setTransactionSuccessful()
                result
            } finally {
                database.endTransaction()
            }
        }
}

internal class AndroidImportDatabase(
    private val database: SQLiteDatabase,
    private val ownsDatabase: Boolean,
) : ImportDatabase {
    override fun query(sql: String, args: List<String>, read: (ImportRow) -> Unit) {
        database.rawQuery(sql, args.toTypedArray()).use { cursor ->
            val row = AndroidImportRow(cursor)
            while (cursor.moveToNext()) read(row)
        }
    }

    override fun insert(sql: String, values: List<Any?>): Boolean =
        database.compileStatement(sql).use { statement ->
            values.forEachIndexed { index, value ->
                when (value) {
                    null -> statement.bindNull(index + 1)
                    is ByteArray -> statement.bindBlob(index + 1, value)
                    is Number -> statement.bindLong(index + 1, value.toLong())
                    else -> statement.bindString(index + 1, value.toString())
                }
            }
            statement.executeUpdateDelete() == 1
        }

    override fun transaction(action: () -> Unit) {
        database.beginTransaction()
        try {
            action()
            database.setTransactionSuccessful()
        } finally {
            database.endTransaction()
        }
    }

    override fun close() {
        if (ownsDatabase) database.close()
    }
}

private class AndroidImportRow(private val cursor: Cursor) : ImportRow {
    override fun text(column: String): String? = cursor.getString(cursor.getColumnIndexOrThrow(column))
    override fun number(column: String): Long? {
        val index = cursor.getColumnIndexOrThrow(column)
        return if (cursor.isNull(index)) null else cursor.getLong(index)
    }
    override fun blob(column: String): ByteArray? = cursor.getBlob(cursor.getColumnIndexOrThrow(column))
}

@Composable
fun rememberBackupPicker(onFile: (() -> InputStream) -> Unit): () -> Unit {
    val resolver = LocalContext.current.contentResolver
    val launcher = rememberLauncherForActivityResult(OpenDocument()) { uri ->
        if (uri != null) onFile { requireNotNull(resolver.openInputStream(uri)) }
    }
    return { launcher.launch(arrayOf("*/*")) }
}
