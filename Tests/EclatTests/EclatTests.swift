import XCTest
@testable import Eclat

/// Tests sans suppression : le garde-fou est interrogé à blanc (`Remover.allowed`),
/// les analyses tournent sur un dossier d'essai créé ici.
final class EclatTests: XCTestCase {
    private var tmp: URL!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("EclatTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp.appendingPathComponent("sub"), withIntermediateDirectories: true)
    }

    func testGardeFouRefuseLesCiblesDangereuses() {
        XCTAssertFalse(Remover.allowed(FS.home))
        XCTAssertFalse(Remover.allowed(FS.h("Documents")))
        XCTAssertFalse(Remover.allowed(FS.h("Library")))
        XCTAssertFalse(Remover.allowed(FS.h("Library/../..")))
        XCTAssertFalse(Remover.allowed(URL(fileURLWithPath: "/")))
        XCTAssertFalse(Remover.allowed(URL(fileURLWithPath: "/System/Library/x")))
        XCTAssertFalse(Remover.allowed(URL(fileURLWithPath: "/Applications/Utilities")))
        XCTAssertFalse(Remover.allowed(URL(fileURLWithPath: "/Library/LaunchDaemons/x.plist")))
        XCTAssertFalse(Remover.allowed(URL(fileURLWithPath: "/Users/Shared/autre/fichier")))
    }

    func testGardeFouAccepteLePerimetrePrevu() {
        XCTAssertTrue(Remover.allowed(FS.h("Library/Caches/x")))
        XCTAssertTrue(Remover.allowed(FS.h("Downloads/installeur.dmg")))
        XCTAssertTrue(Remover.allowed(URL(fileURLWithPath: "/Applications/Foo.app")))
    }

    func testTailleGrosFichiersEtDoublons() throws {
        try Data(count: 3_000_000).write(to: tmp.appendingPathComponent("a.bin"))
        try Data(count: 3_000_000).write(to: tmp.appendingPathComponent("sub/b.bin"))
        try Data(repeating: 7, count: 3_000_000).write(to: tmp.appendingPathComponent("c.bin"))

        let size = FS.size(tmp)
        XCTAssertGreaterThanOrEqual(size, 8_500_000)
        XCTAssertLessThan(size, 10_000_000)

        let big = BigFileScanner.scan(root: tmp, minSize: 1_000_000, includeLibrary: true, cancel: CancelFlag()) { _ in }
        XCTAssertEqual(big.count, 3)
        XCTAssertTrue(BigFileScanner.scan(root: tmp, minSize: 5_000_000, includeLibrary: true, cancel: CancelFlag()) { _ in }.isEmpty)

        let dups = DupScanner.scan(roots: [tmp], minSize: 1_000_000, cancel: CancelFlag()) { _ in }
        XCTAssertEqual(dups.count, 1)
        XCTAssertEqual(dups.first?.files.count, 2)
        XCTAssertEqual(dups.first?.files.filter { $0.selected }.count, 1, "un exemplaire reste toujours décoché")
        XCTAssertEqual(dups.first?.wasted, 3_000_000)
    }

    func testAnalyseAnnuleeNeRendRien() throws {
        try Data(count: 2_000_000).write(to: tmp.appendingPathComponent("a.bin"))
        try Data(count: 2_000_000).write(to: tmp.appendingPathComponent("b.bin"))
        let cancel = CancelFlag()
        cancel.cancel()
        XCTAssertTrue(DupScanner.scan(roots: [tmp], minSize: 1_000_000, cancel: cancel) { _ in }.isEmpty)
    }

    func testProjetsDeDevDetecteSeulementLeRegenerable() throws {
        let proj = tmp.appendingPathComponent("site")
        let nm = proj.appendingPathComponent("node_modules/lib")
        try FileManager.default.createDirectory(at: nm, withIntermediateDirectories: true)
        try Data(count: 6_000_000).write(to: nm.appendingPathComponent("gros.js"))
        // Un dossier « target » sans Cargo.toml ne doit pas être proposé.
        let target = proj.appendingPathComponent("target")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try Data(count: 6_000_000).write(to: target.appendingPathComponent("donnees.bin"))

        let found = DevPurge.scan(roots: [tmp], cancel: CancelFlag())
        XCTAssertEqual(found.map { $0.url.lastPathComponent }, ["node_modules"])
    }

    func testMemoireEnUnitesBinaires() {
        let huitGo: Int64 = 8 * 1024 * 1024 * 1024
        XCTAssertTrue(FS.fmtMem(huitGo).hasPrefix("8"), FS.fmtMem(huitGo))
        XCTAssertFalse(FS.fmtMem(huitGo).contains("8,59"))
    }

    func testBibliothequesProtegees() {
        XCTAssertFalse(Remover.allowed(FS.h("Pictures/Photos Library.photoslibrary")), "bibliothèque Photos")
        XCTAssertFalse(Remover.allowed(FS.h("Music/Music/Music Library.musiclibrary")), "bibliothèque Musique")
        XCTAssertFalse(Remover.allowed(FS.h("Pictures/Photos Library.photoslibrary/originals/a.heic")), "contenu d'une bibliothèque")
        XCTAssertTrue(Remover.allowed(FS.h("Pictures/vacances.mov")), "un fichier ordinaire reste supprimable")
    }

    func testGrosFichiersIgnoreLesBibliotheques() throws {
        let lib = tmp.appendingPathComponent("Photos Library.photoslibrary/originals")
        try FileManager.default.createDirectory(at: lib, withIntermediateDirectories: true)
        try Data(count: 3_000_000).write(to: lib.appendingPathComponent("photo.heic"))
        try Data(count: 3_000_000).write(to: tmp.appendingPathComponent("video.mov"))
        let found = BigFileScanner.scan(root: tmp, minSize: 1_000_000, includeLibrary: true, cancel: CancelFlag()) { _ in }
        XCTAssertEqual(found.map { $0.url.lastPathComponent }, ["video.mov"])
    }

    func testScoreDeSecurite() {
        let ok = SecCheck(id: "a", title: "", status: .ok, detail: "", advice: "", weight: 10)
        let bad = SecCheck(id: "b", title: "", status: .bad, detail: "", advice: "", weight: 10)
        let unknown = SecCheck(id: "c", title: "", status: .unknown, detail: "", advice: "", weight: 50)
        XCTAssertEqual(SecurityEngine.score([ok, ok]), 100)
        XCTAssertEqual(SecurityEngine.score([ok, bad]), 50)
        XCTAssertEqual(SecurityEngine.score([ok, unknown]), 100, "un contrôle illisible ne pénalise pas")
        XCTAssertEqual(SecurityEngine.score([]), 0)
    }

    func testNettoyageRienDeCocheEnCategoriePrudente() {
        let cats = CleanEngine.scan(running: []) { _ in }
        XCTAssertEqual(cats.count, 9)
        for c in cats where c.safety == .prudent {
            XCTAssertFalse(c.items.contains { $0.selected }, "\(c.title) ne doit rien cocher d'office")
        }
    }
}
