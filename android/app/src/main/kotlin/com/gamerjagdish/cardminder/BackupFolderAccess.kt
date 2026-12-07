package com.gamerjagdish.cardminder

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import java.io.IOException

/**
 * Saves backups into a folder the user picked with the system folder picker.
 * The picker gives a `content://` tree URI with a lasting permission, which
 * works for any folder, including ones a plain file path can't reach.
 */
object BackupFolderAccess {

    /** True when the app still holds write access and the folder still exists. */
    fun canWrite(context: Context, treeUri: Uri): Boolean {
        val hasGrant = context.contentResolver.persistedUriPermissions.any {
            it.uri == treeUri && it.isWritePermission
        }
        if (!hasGrant) return false

        return try {
            context.contentResolver.query(
                folderDocument(treeUri),
                arrayOf(Document.COLUMN_FLAGS),
                null,
                null,
                null,
            )?.use { cursor ->
                cursor.moveToFirst() &&
                    (cursor.getInt(0) and Document.FLAG_DIR_SUPPORTS_CREATE) != 0
            } ?: false
        } catch (_: Exception) {
            // The folder was deleted, moved, or its storage was removed.
            false
        }
    }

    /** Creates [fileName] in the folder and writes [content] to it. */
    fun writeFile(context: Context, treeUri: Uri, fileName: String, content: ByteArray) {
        val resolver = context.contentResolver
        // octet-stream keeps the name as given, without adding an extension.
        val file = DocumentsContract.createDocument(
            resolver,
            folderDocument(treeUri),
            "application/octet-stream",
            fileName,
        ) ?: throw IOException("Could not create $fileName")

        try {
            val stream = resolver.openOutputStream(file, "w")
                ?: throw IOException("Could not open $fileName")
            stream.use { it.write(content) }
        } catch (e: Exception) {
            // Don't leave an empty or half-written backup behind.
            DocumentsContract.deleteDocument(resolver, file)
            throw e
        }
    }

    private fun folderDocument(treeUri: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(
            treeUri,
            DocumentsContract.getTreeDocumentId(treeUri),
        )
}
