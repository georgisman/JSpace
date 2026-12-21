"""Set up a Finder window without mounting a volume or sending Apple events.

The generated FinderLayout.bin is checked in. Only the optional --template
step needs ds-store 1.3.1 and mac-alias 2.2.2. Normal builds use Python's
standard library and replace template markers with actual HFS+ metadata.
"""
import datetime
from pathlib import Path
import stat
from struct import pack, unpack_from
import sys

TEMPLATE = Path(__file__).with_name("FinderLayout.bin")
ART = ".background.tiff"
VOL = "JSpace"
VOL_TIME, ART_TIME = 0xD85A4312, 0xD8BD3421  # Seconds since 1904
ART_ID = 0x1D325A21


def template():
    from ds_store import DSStore
    import mac_alias as mac
    from mac_alias.utils import mac_epoch

    mount = "/Volumes/" + VOL
    created = mac_epoch + datetime.timedelta(seconds=VOL_TIME)
    added = mac_epoch + datetime.timedelta(seconds=ART_TIME)
    volume = mac.VolumeInfo(VOL, created, b"H+", mac.ALIAS_FIXED_DISK, 0, bytes(2),
                            posix_path=mount)
    art = mac.TargetInfo(mac.ALIAS_KIND_FILE, ART, 2, ART_ID, added, bytes(4), bytes(4),
                         folder_name=VOL, carbon_path=VOL + ":" + ART, posix_path="/" + ART)
    alias = mac.Alias(volume=volume, target=art)
    with DSStore.open(str(TEMPLATE), "w+") as layout:
        root = layout["."]
        root["vSrn"] = "long", 1
        root["bwsp"] = dict(WindowBounds="{{180, 130}, {660, 430}}",
                            ShowStatusBar=False, ShowTabView=False, ShowToolbar=False,
                            ShowSidebar=False, ContainerShowSidebar=False, ShowPathbar=False,
                            PreviewPaneVisibility=False, SidebarWidth=0)
        root["icvp"] = dict(viewOptionsVersion=1, backgroundType=2,
                            backgroundImageAlias=alias.to_bytes(),
                            backgroundColorRed=0.063, backgroundColorGreen=0.071,
                            backgroundColorBlue=0.086, gridOffsetX=0.0, gridOffsetY=0.0,
                            gridSpacing=100.0, arrangeBy="none", showIconPreview=True,
                            showItemInfo=False, labelOnBottom=True, textSize=13.0,
                            iconSize=112.0, scrollPositionX=0.0, scrollPositionY=0.0)
        # Retain legacy picture records alongside icvp. Finder can resolve
        # the alias on a read-only volume without a host-specific bookmark.
        root["BKGD"] = "blob", pack(">4sII", b"PctB", len(alias.to_bytes()), 0)
        root["pict"] = "blob", alias.to_bytes()
        root["icvl"] = "type", "icnv"
        layout["JSpace.app"]["Iloc"] = (170, 207)
        layout["Applications"]["Iloc"] = (490, 207)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def records(data, base, block, header):
    # The small HFS+ image made by makehybrid has one contiguous catalog.
    # Refuse to patch any other layout. Offsets follow Apple TN1150.
    catalog_block, count = unpack_from(">II", header, 288)
    catalog = base + block * catalog_block
    length = unpack_from(">Q", header, 272)[0]
    require(length <= count * block, "Fragmented catalog")
    node_size = unpack_from(">H", data, catalog + 32)[0]
    node = unpack_from(">I", data, catalog + 24)[0]
    seen = set()
    while node:
        require(node not in seen and (node + 1) * node_size <= length, "Bad catalog node")
        seen.add(node)
        start = catalog + node_size * node
        total = unpack_from(">H", data, start + 10)[0]
        for i in range(total):
            offset = start + unpack_from(">H", data, start + node_size - 2 * (i + 1))[0]
            key_length, parent, chars = unpack_from(">HIH", data, offset)
            name = data[offset + 8:offset + 8 + 2 * chars].decode("utf-16be")
            entry = offset + 2 + key_length
            kind = unpack_from(">H", data, entry)[0]
            if kind in (1, 2):  # HFS+ folder or file record
                yield parent, name, entry
        node = unpack_from(">I", data, start)[0]


def bind(image, stage):
    data = image.read_bytes()
    require(data[512:514] == b"PM" and data[1072:1081] == b"Apple_HFS", "Unexpected partition map")
    base = 512 * unpack_from(">I", data, 1032)[0]
    header = data[base + 1024:base + 1536]
    require(header[:2] == b"H+" and unpack_from(">I", header, 88)[0] == 2,
            "Missing HFS+ volume or Finder open-folder flag")
    block = unpack_from(">I", header, 40)[0]
    entries = {}
    icon_locations = []
    paths = {1: None}
    for parent, name, offset in records(data, base, block, header):
        cnid, created = unpack_from(">II", data, offset + 8)
        mode = unpack_from(">H", data, offset + 42)[0]
        path = (paths[parent] / name) if parent != 1 else Path(".")
        if parent == 1:
            require(name == VOL and cnid == 2, "Wrong volume name")
        paths[cnid] = path
        entries[path] = cnid, created, offset
        # makehybrid fills Finder's icon location with (-1,-1) for every
        # entry, including files inside signed bundles. On copy, HFS+ exposes
        # this as com.apple.FinderInfo and strict codesign verification fails.
        # Only normalize this exact placeholder in our newly created catalog.
        # Leave the volume icon, Applications link and Finder layout alone.
        if path.parts[:1] == ("JSpace.app",):
            finder = data[offset + 48:offset + 80]
            if finder == bytes(10) + bytes.fromhex("ffffffff") + bytes(18):
                icon_locations.append(offset + 58)
            else:
                require(finder == bytes(32), "Unexpected Finder metadata in " + str(path))
        if stat.S_ISDIR(mode):
            continue
        length = unpack_from(">Q", data, offset + 88)[0]
        start, blocks = unpack_from(">II", data, offset + 104)
        require(length <= blocks * block, "Unexpected fragmented file")
        pos = base + block * start
        file = stage / path
        if path == Path("Applications"):
            require(stat.S_ISLNK(mode) and file.is_symlink(), "Missing Applications symlink")
            expected = b"/Applications"
        else:
            require(stat.S_ISREG(mode) and file.is_file(), "Unexpected installer entry")
            expected = file.read_bytes()
        require(data[pos:pos + length] == expected, "Payload mismatch: " + str(path))
        if path == Path("JSpace.app/Contents/MacOS/JSpace"):
            require(mode & 0o111, "Executable permissions lost")
        if path == Path(".DS_Store"):
            target = pos
    require(set(entries) == {Path(".")} | {p.relative_to(stage) for p in stage.rglob("*")},
            "Installer file list mismatch")
    _, volume_time, root_offset = entries[Path(".")]
    art_id, art_time, _ = entries[Path(ART)]
    layout = TEMPLATE.read_bytes()
    for marker, actual, occurrences in (
        (pack(">I", VOL_TIME), pack(">I", volume_time), 4),
        (pack(">I", ART_TIME), pack(">I", art_time), 4),
        (pack(">I", ART_ID), pack(">I", art_id), 2),
    ):
        require(layout.count(marker) == occurrences, "Invalid Finder layout marker " + marker.hex())
        layout = layout.replace(marker, actual)
    require(data[target:target + len(layout)] == TEMPLATE.read_bytes(), "Template mismatch")
    with image.open("r+b") as output:
        for location in icon_locations:
            output.seek(location)
            output.write(bytes(4))
        output.seek(target)
        output.write(layout)
        # Some makehybrid versions discard the root folder's custom icon bit.
        flags = unpack_from(">H", data, root_offset + 56)[0]
        output.seek(root_offset + 56)
        output.write(pack(">H", flags | 0x0400))
    with image.open("rb") as check:
        for path, (_, _, offset) in entries.items():
            if path.parts[:1] == ("JSpace.app",):
                check.seek(offset + 48)
                require(check.read(32) == bytes(32), "Invalid bundle metadata in " + str(path))
    print("Verified installer payload, bundle metadata, Applications link, Finder layout and background.")


if __name__ == "__main__":
    if sys.argv[1:] == ["--template"]:
        template()
    elif len(sys.argv) == 3:
        bind(Path(sys.argv[1]), Path(sys.argv[2]))
    else:
        sys.exit("Usage: layout.py raw.dmg stage-folder | --template")
