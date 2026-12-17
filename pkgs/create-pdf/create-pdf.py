"""Assemble a PDF from local images and PDF pages selected in Nautilus."""

from contextlib import ExitStack
from io import BytesIO
import os
from pathlib import Path
import sys
import tempfile
from threading import Thread

import cairo
import gi
import img2pdf
import pikepdf
from PIL import Image, ImageOps

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
gi.require_version("Poppler", "0.18")
gi.require_foreign("cairo")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk, Pango, Poppler


EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}
FORMATS = {"JPEG", "PNG", "WEBP"}


def save_pdf(pages, destination, a4):
    if any(destination.resolve() == path.resolve() for path, _ in pages):
        raise ValueError("Choose a filename different from the source PDF.")

    options = {
        "first_frame_only": True,
        "rotation": img2pdf.Rotation.ifvalid,
    }
    if a4:
        options["layout_fun"] = img2pdf.get_layout_fun(
            pagesize=(img2pdf.mm_to_pt(210), img2pdf.mm_to_pt(297)),
            auto_orient=True,
        )

    # Render beside the destination so failure leaves any previous PDF intact.
    with tempfile.NamedTemporaryFile(dir=destination.parent, delete=False) as output:
        temporary = Path(output.name)
        try:
            with output, pikepdf.Pdf.new() as merged, ExitStack() as sources:
                documents = {}
                version = merged.pdf_version
                for path, index in pages:
                    try:
                        if index is None:
                            data = BytesIO(img2pdf.convert(str(path), **options))
                            with pikepdf.Pdf.open(data) as image_pdf:
                                merged.pages.append(image_pdf.pages[0])
                                version = max(version, image_pdf.pdf_version)
                        else:
                            if path not in documents:
                                documents[path] = sources.enter_context(
                                    pikepdf.Pdf.open(path)
                                )
                            merged.pages.append(documents[path].pages[index])
                            version = max(version, documents[path].pdf_version)
                    except Exception as exc:
                        raise ValueError(f"{page_label(path, index)}: {exc}") from exc
                merged.save(output, min_version=version)
            os.replace(temporary, destination)
        finally:
            temporary.unlink(missing_ok=True)


def page_label(path, index):
    return path.name if index is None else f"{path.name} · Page {index + 1}"


def pdf_thumbnail(page):
    width, height = page.get_size()
    scale = min(72 / width, 56 / height)
    surface = cairo.ImageSurface(
        cairo.FORMAT_ARGB32, max(1, round(width * scale)), max(1, round(height * scale))
    )
    context = cairo.Context(surface)
    context.set_source_rgb(1, 1, 1)
    context.paint()
    context.scale(scale, scale)
    page.render(context)
    with BytesIO() as png:
        surface.write_to_png(png)
        return Gdk.Texture.new_from_bytes(GLib.Bytes.new(png.getvalue()))


class Window(Adw.ApplicationWindow):
    def __init__(self, app, paths):
        super().__init__(
            application=app, title="Create PDF", default_width=480, default_height=520
        )
        self.folder = paths[0].parent if paths else None
        self.dragged = None
        self.busy = False
        self.connect("close-request", lambda *_: self.busy)

        view = Adw.ToolbarView()
        view.add_top_bar(Adw.HeaderBar())
        self.set_content(view)
        self.controls = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            spacing=12,
            margin_top=12,
            margin_bottom=12,
            margin_start=12,
            margin_end=12,
        )
        view.set_content(self.controls)

        self.rows = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
        self.rows.add_css_class("boxed-list")
        self.rows.set_placeholder(
            Gtk.Label(label="Add PDFs or JPEG, PNG and WebP images")
        )
        scroll = Gtk.ScrolledWindow(
            vexpand=True, child=self.rows, hscrollbar_policy=Gtk.PolicyType.NEVER
        )
        self.controls.append(scroll)

        actions = Gtk.Box(spacing=8)
        self.controls.append(actions)
        add = Gtk.Button(label="Add Files…")
        add.connect("clicked", self.choose_files)
        actions.append(add)
        self.size = Gtk.DropDown.new_from_strings(["Original size", "A4"])
        self.size.set_tooltip_text(
            "Image page size. Imported PDF pages keep their size."
        )
        self.size.set_hexpand(True)
        actions.append(self.size)
        self.create = Gtk.Button(label="Create PDF…", sensitive=False)
        self.create.add_css_class("suggested-action")
        self.create.connect("clicked", self.choose_destination)
        actions.append(self.create)
        self.add_files(paths)

    def error(self, title, detail):
        dialog = Adw.AlertDialog(heading=title, body=str(detail))
        dialog.add_response("close", "Close")
        dialog.present(self)

    def add_files(self, paths):
        errors = []
        for path in paths:
            try:
                if path.suffix.lower() == ".pdf":
                    document = Poppler.Document.new_from_file(path.as_uri(), None)
                    for index in range(document.get_n_pages()):
                        self.add_row(
                            path, index, pdf_thumbnail(document.get_page(index))
                        )
                else:
                    if path.suffix.lower() not in EXTENSIONS:
                        raise ValueError("Choose a PDF, JPEG, PNG or WebP file")
                    with Image.open(path) as image:
                        if image.format not in FORMATS:
                            raise ValueError("Unsupported image format")
                        image.thumbnail((72, 56))
                        thumb = ImageOps.exif_transpose(image).convert("RGBA")
                    texture = Gdk.MemoryTexture.new(
                        thumb.width,
                        thumb.height,
                        Gdk.MemoryFormat.R8G8B8A8,
                        GLib.Bytes.new(thumb.tobytes()),
                        thumb.width * 4,
                    )
                    self.add_row(path, None, texture)
                if self.folder is None:
                    self.folder = path.parent
            except (
                OSError,
                ValueError,
                ZeroDivisionError,
                GLib.Error,
                cairo.Error,
                Image.DecompressionBombError,
            ) as exc:
                errors.append(f"{path.name}: {exc}")
        self.update_create()
        if errors:
            GLib.idle_add(
                self.error, "Some files could not be fully added", "\n".join(errors)
            )

    def add_row(self, path, index, texture):
        row = Gtk.ListBoxRow(activatable=False)
        row.page = path, index
        box = Gtk.Box(
            spacing=8, margin_top=6, margin_bottom=6, margin_start=8, margin_end=8
        )
        row.set_child(box)
        handle = Gtk.Image.new_from_icon_name("list-drag-handle-symbolic")
        handle.set_tooltip_text("Drag to reorder")
        box.append(handle)
        picture = Gtk.Picture.new_for_paintable(texture)
        picture.set_size_request(72, 56)
        box.append(picture)
        label = Gtk.Label(
            label=page_label(path, index),
            hexpand=True,
            xalign=0,
            max_width_chars=34,
            ellipsize=Pango.EllipsizeMode.END,
            tooltip_text=str(path),
        )
        box.append(label)
        remove = Gtk.Button(
            icon_name="list-remove-symbolic",
            valign=Gtk.Align.CENTER,
            tooltip_text="Remove page",
        )
        remove.connect("clicked", self.remove_row, row)
        box.append(remove)

        drag = Gtk.DragSource(actions=Gdk.DragAction.MOVE)
        drag.set_content(Gdk.ContentProvider.new_for_value("create-pdf-page"))
        drag.connect("drag-begin", self.begin_drag, row)
        drag.connect("drag-end", self.end_drag)
        handle.add_controller(drag)
        drop = Gtk.DropTarget.new(str, Gdk.DragAction.MOVE)
        drop.connect("drop", self.drop_row, row)
        row.add_controller(drop)
        self.rows.append(row)

    def begin_drag(self, _source, _drag, row):
        self.dragged = row

    def end_drag(self, *_args):
        self.dragged = None

    def drop_row(self, _target, _value, _x, y, row):
        source = self.dragged
        if source is None or source is row:
            return False
        index = row.get_index() + int(y >= row.get_height() / 2)
        index -= int(source.get_index() < index)
        self.rows.remove(source)
        self.rows.insert(source, index)
        return True

    def remove_row(self, _button, row):
        self.rows.remove(row)
        self.update_create()

    def update_create(self):
        self.create.set_sensitive(self.rows.get_row_at_index(0) is not None)

    def choose_files(self, _button):
        dialog = Gtk.FileDialog(title="Add Files")
        if self.folder:
            dialog.set_initial_folder(Gio.File.new_for_path(str(self.folder)))
        supported = Gtk.FileFilter(name="PDF, JPEG, PNG and WebP")
        for extension in sorted(EXTENSIONS | {".pdf"}):
            supported.add_suffix(extension[1:])
        filters = Gio.ListStore.new(Gtk.FileFilter)
        filters.append(supported)
        dialog.set_filters(filters)
        dialog.open_multiple(self, None, self.files_chosen)

    def files_chosen(self, dialog, result):
        try:
            files = dialog.open_multiple_finish(result)
        except GLib.Error as exc:
            self.chooser_error(exc)
            return
        paths = [Path(file.get_path()) for file in files if file.get_path() is not None]
        self.add_files(sorted(paths, key=natural_key))
        if len(paths) != files.get_n_items():
            self.error("Some files could not be added", "Choose files stored locally.")

    def choose_destination(self, _button):
        dialog = Gtk.FileDialog(title="Save PDF", initial_name="Document.pdf")
        if self.folder:
            dialog.set_initial_folder(Gio.File.new_for_path(str(self.folder)))
        dialog.save(self, None, self.destination_chosen)

    def chooser_error(self, exc):
        if not exc.matches(Gtk.DialogError.quark(), Gtk.DialogError.DISMISSED):
            self.error("File chooser error", exc.message)

    def destination_chosen(self, dialog, result):
        try:
            file = dialog.save_finish(result)
        except GLib.Error as exc:
            self.chooser_error(exc)
            return
        location = file.get_path()
        if location is None:
            self.error("Cannot save PDF", "Choose a local destination.")
            return
        destination = Path(location)
        if destination.suffix.lower() != ".pdf":
            self.error("Cannot save PDF", "Enter a filename ending in .pdf.")
            return

        pages = []
        row = self.rows.get_row_at_index(0)
        while row is not None:
            pages.append(row.page)
            row = self.rows.get_row_at_index(len(pages))

        self.busy = True
        self.controls.set_sensitive(False)
        self.create.set_label("Creating PDF…")
        Thread(
            target=self.generate,
            args=(pages, destination, self.size.get_selected() == 1),
            daemon=True,
        ).start()

    def generate(self, pages, destination, a4):
        try:
            save_pdf(pages, destination, a4)
        except Exception as exc:
            GLib.idle_add(self.finished, destination, str(exc))
        else:
            GLib.idle_add(self.finished, destination, None)

    def finished(self, destination, error):
        self.busy = False
        self.controls.set_sensitive(True)
        self.create.set_label("Create PDF…")
        if error is not None:
            self.error("Could not create PDF", error)
        else:
            try:
                Gio.AppInfo.launch_default_for_uri(destination.as_uri(), None)
            except GLib.Error as exc:
                self.error(
                    "PDF saved but could not be opened", f"{destination}\n{exc.message}"
                )


def natural_key(path):
    return GLib.utf8_collate_key_for_filename(path.name.casefold(), -1), str(path)


def main():
    paths = sorted((Path(arg).absolute() for arg in sys.argv[1:]), key=natural_key)
    app = Adw.Application(flags=Gio.ApplicationFlags.NON_UNIQUE)
    app.connect("activate", lambda app: Window(app, paths).present())
    return app.run([sys.argv[0]])


if __name__ == "__main__":
    sys.exit(main())
