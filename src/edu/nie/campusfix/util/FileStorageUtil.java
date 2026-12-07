package edu.nie.campusfix.util;

import edu.nie.campusfix.exception.StorageException;
import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.AtomicMoveNotSupportedException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.util.ArrayList;
import java.util.List;
import java.util.Properties;
import java.util.stream.Stream;

/**
 * Robust file persistence utility implementing atomic writes, UTF-8 property streams,
 * directory auto-creation, and corrupted file isolation.
 */
public final class FileStorageUtil {

    private FileStorageUtil() {
        // Utility
    }

    /**
     * Checks real directory writability safely across Linux, macOS, and Windows NTFS drives
     * (works around JDK Windows ACL false-negatives on Files.isWritable for non-system drives).
     */
    private static boolean isDirectoryActuallyWritable(Path dir) {
        if (dir == null || !Files.isDirectory(dir)) {
            return false;
        }
        try {
            if (Files.isWritable(dir)) {
                return true;
            }
        } catch (SecurityException ignored) {
            return false;
        }
        try {
            Path probe = Files.createTempFile(dir, ".cf_write_check_", ".tmp");
            Files.deleteIfExists(probe);
            return true;
        } catch (IOException | SecurityException e) {
            return false;
        }
    }

    /**
     * Checks whether a candidate directory is a writable CampusFix project, portable bundle,
     * or standalone jpackage application root.
     */
    private static boolean isWritableWorkspaceDir(Path dir) {
        if (dir == null) {
            return false;
        }
        try {
            Path normalized = dir.toAbsolutePath().normalize();
            if (!Files.isDirectory(normalized)) {
                return false;
            }
            Path dataRoot = normalized.resolve("data");
            boolean hasWorkspaceMarker = Files.isDirectory(dataRoot)
                    || Files.exists(normalized.resolve("compile.sh"))
                    || Files.exists(normalized.resolve("compile.bat"))
                    || Files.exists(normalized.resolve("Launch-Windows.bat"))
                    || Files.exists(normalized.resolve("CampusFix.exe"))
                    || Files.exists(normalized.resolve("CampusFix-1.0.0.jar"))
                    || Files.isDirectory(normalized.resolve("src"));
            if (!hasWorkspaceMarker) {
                return false;
            }
            if (Files.isDirectory(dataRoot)) {
                return isDirectoryActuallyWritable(dataRoot);
            }
            return isDirectoryActuallyWritable(normalized);
        } catch (SecurityException e) {
            return false;
        }
    }

    /**
     * Resolves the writable application base directory across IDE, CLI, double-clicked JAR,
     * portable bundle, jpackage app-image, or read-only system installation (/opt or Program Files).
     */
    private static Path resolveWritableBaseDir() {
        Path cwd = Path.of(".").toAbsolutePath().normalize();
        if (isWritableWorkspaceDir(cwd)) {
            return cwd;
        }
        try {
            var codeSource = FileStorageUtil.class.getProtectionDomain().getCodeSource();
            if (codeSource != null && codeSource.getLocation() != null) {
                Path codePath = Path.of(codeSource.getLocation().toURI()).toAbsolutePath().normalize();
                Path parentDir = Files.isDirectory(codePath) ? codePath : codePath.getParent();
                if (isWritableWorkspaceDir(parentDir)) {
                    return parentDir;
                }
                if (parentDir != null && isWritableWorkspaceDir(parentDir.getParent())) {
                    return parentDir.getParent();
                }
            }
        } catch (Exception ignored) {
            // Fall through to user home directory
        }
        String userHome = System.getProperty("user.home", ".");
        return Path.of(userHome, ".campusfix");
    }

    /**
     * Resolves a writable default data directory: uses local ./data/<subDir> when running
     * inside a writable project/portable workspace, or falls back to <user.home>/.campusfix/data/<subDir>
     * when launched from a system-wide installation (such as /opt/campusfix or Program Files).
     */
    public static Path resolveDefaultDataDir(String subDir) {
        return resolveWritableBaseDir().resolve("data").resolve(subDir);
    }

    /**
     * Resolves a writable default reports directory for CSV exports and guarantees it exists.
     */
    public static Path resolveDefaultReportsDir() {
        return ensureDirectory(resolveWritableBaseDir().resolve("reports"));
    }

    /**
     * Guarantees target directory exists.
     */
    public static Path ensureDirectory(Path dir) {
        if (dir == null) {
            return null;
        }
        try {
            if (!Files.exists(dir)) {
                Files.createDirectories(dir);
            }
            return dir;
        } catch (IOException e) {
            throw new StorageException("Failed to create storage directory: " + dir, e);
        }
    }
    /**
     * Safely resolves a record file path within the specified directory, preventing path traversal attacks.
     */
    public static Path resolveSafePath(Path baseDir, String id, String extension) {
        if (id == null || id.isBlank() || id.contains("/") || id.contains("\\") || id.contains("..")) {
            throw new StorageException("Invalid record identifier: " + id);
        }
        Path normalizedBase = baseDir.toAbsolutePath().normalize();
        Path resolved = normalizedBase.resolve(id + extension).normalize();
        if (!resolved.startsWith(normalizedBase)) {
            throw new StorageException("Path traversal attempt detected: " + id);
        }
        return resolved;
    }


    /**
     * Atomically writes properties to disk by staging via a temporary file in the same directory.
     */
    public static void savePropertiesAtomically(Path targetPath, Properties props, String comments) {
        ensureDirectory(targetPath.getParent());
        Path tempPath = targetPath.resolveSibling(targetPath.getFileName().toString() + ".tmp." + System.nanoTime());

        try {
            try (BufferedWriter writer = Files.newBufferedWriter(tempPath, StandardCharsets.UTF_8,
                    StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING, StandardOpenOption.WRITE)) {
                props.store(writer, comments);
            }

            try {
                Files.move(tempPath, targetPath, StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING);
            } catch (AtomicMoveNotSupportedException e) {
                Files.move(tempPath, targetPath, StandardCopyOption.REPLACE_EXISTING);
            }
        } catch (IOException e) {
            try {
                Files.deleteIfExists(tempPath);
            } catch (IOException cleanupEx) {
                e.addSuppressed(cleanupEx);
                System.err.println("[CampusFix] Failed to remove temporary file " + tempPath + ": " + cleanupEx.getMessage());
            }
            throw new StorageException("Failed to atomically save properties to: " + targetPath, e);
        }
    }

    /**
     * Safely loads properties from a path.
     */
    public static Properties loadProperties(Path targetPath) {
        if (!Files.exists(targetPath)) {
            throw new StorageException("Properties file does not exist: " + targetPath);
        }
        Properties props = new Properties();
        try (BufferedReader reader = Files.newBufferedReader(targetPath, StandardCharsets.UTF_8)) {
            props.load(reader);
            return props;
        } catch (IOException | IllegalArgumentException e) {
            quarantineCorruptFile(targetPath);
            throw new StorageException("Corrupted properties file encountered and isolated: " + targetPath, e);
        }
    }

    /**
     * Quarantines a malformed or unreadable file by renaming it with .corrupt suffix.
     */
    public static void quarantineCorruptFile(Path file) {
        try {
            if (Files.exists(file)) {
                Path corruptPath = file.resolveSibling(file.getFileName().toString() + ".corrupt." + System.currentTimeMillis());
                Files.move(file, corruptPath, StandardCopyOption.REPLACE_EXISTING);
                System.err.println("[CampusFix] Isolated corrupted record to: " + corruptPath);
            }
        } catch (IOException e) {
            System.err.println("[CampusFix] Failed to isolate corrupted record: " + file + " (" + e.getMessage() + ")");
        }
    }

    /**
     * Returns all .properties files located in a directory.
     */
    public static List<Path> listPropertiesFiles(Path dir) {
        if (!Files.exists(dir)) {
            return List.of();
        }
        try (Stream<Path> stream = Files.list(dir)) {
            List<Path> files = new ArrayList<>();
            stream.filter(Files::isRegularFile)
                  .filter(p -> p.getFileName().toString().endsWith(".properties"))
                  .forEach(files::add);
            return files;
        } catch (IOException e) {
            throw new StorageException("Failed to list files in directory: " + dir, e);
        }
    }
}
