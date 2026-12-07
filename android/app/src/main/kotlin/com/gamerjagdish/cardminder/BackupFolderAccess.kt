package com.gamerjagdish.cardminder

import android.content.Context
import android.content.Intent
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
    fun canWrite(context: Context, folder: Uri): Boolean {
        val treeUri = persistedFolder(context, folder) ?: return false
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
    fun writeFile(context: Context, folder: Uri, fileName: String, content: ByteArray) {
        val treeUri = persistedFolder(context, folder)
            ?: throw IOException("CardMinder no longer has access to the backup folder")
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

    /** Gives up the app's lasting access to [folder], if it still has it. */
    fun release(context: Context, folder: Uri) {
        val treeUri = persistedFolder(context, folder) ?: return
        context.contentResolver.releasePersistableUriPermission(
            treeUri,
            Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
        )
    }

    /**
     * The folder exactly as Android stored the app's write access to it.
     * The provider name is compared without case because Dart's Uri
     * lowercases it, while Android compares URIs case by case.
     */
    private fun persistedFolder(context: Context, folder: Uri): Uri? =
        context.contentResolver.persistedUriPermissions.firstOrNull {
            it.isWritePermission &&
                it.uri.scheme == folder.scheme &&
                it.uri.authority.equals(folder.authority, ignoreCase = true) &&
                it.uri.encodedPath == folder.encodedPath
        }?.uri

    private fun folderDocument(treeUri: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(
            treeUri,
            DocumentsContract.getTreeDocumentId(treeUri),
        )
}
