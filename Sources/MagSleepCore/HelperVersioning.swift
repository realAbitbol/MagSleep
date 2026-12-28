public enum HelperVersioning {
    public static func shouldReinstall(installedRevision: String?, bundledRevision: String) -> Bool {
    public static func shouldReinstall(installedContentHash: String?, bundledContentHash: String?) -> Bool {