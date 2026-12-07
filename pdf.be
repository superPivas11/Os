# ============================================================
# pdf.be - минималистичный PDF viewer для ESP32 Mini-OS.
#
# Один файл, без require() и без вспомогательных .be-модулей.
# view /home/book.pdf
#
# Текст извлекается из PDF и показывается как в nano.
# Растровые страницы и JPEG-картинки показываются на весь экран.
# Повторное нажатие I переключает картинки страницы.
# ============================================================

class PDFViewer
  var path
  var page
  var page_count
  var line
  var scroll
  var lines
  var image_index
  var page_info
  var closed

  def init(filename)
    self.path = filename
    self.page = 0
    self.line = 0
    self.scroll = 0
    self.lines = []
    self.image_index = 0
    self.page_info = nil
    self.closed = false
    self.page_count = 0
  end

  def _trim(s)
    var a = 0
    var b = size(s)
    while a < b && (s[a] == " " || s[a] == "\t")
      a += 1
    end
    while b > a && (s[b - 1] == " " || s[b - 1] == "\t")
      b -= 1
    end
    if a == 0 && b == size(s)
      return s
    end
    var out = ""
    while a < b
      out += s[a]
      a += 1
    end
    return out
  end

  def _push_wrapped(out, text)
    var current = ""
    var i = 0
    while i < size(text)
      var ch = text[i]
      if ch == "\r"
        i += 1
      elif ch == "\n"
        out.push(current)
        current = ""
        i += 1
      elif ch == "\t"
        current += " "
        i += 1
      else
        if size(current) >= 26
          out.push(current)
          current = ""
        end
        current += ch
        i += 1
      end
    end
    out.push(current)
  end

  def _format(text)
    var out = []
    self._push_wrapped(out, text)
    while size(out) > 1 && out[-1] == ""
      out.pop()
    end
    return out
  end

  def _short(s, n)
    if size(s) <= n
      return s
    end
    var out = ""
    var i = 0
    while i < n
      out += s[i]
      i += 1
    end
    return out
  end

  def _title()
    var total = str(self.page_count)
    var current = str(self.page + 1)
    var title = "PDF " + current + "/" + total
    if self.page_info != nil && self.page_info["images"] > 0
      title += "  I:" + str(self.page_info["images"])
    end
    return self._short(title, 26)
  end

  def _draw(message, color)
    gfx.clear(gfx.BLACK)
    gfx.fillrect(0, 0, gfx.W, 9, gfx.BLUE)
    gfx.text(1, 1, self._title(), gfx.WHITE, 1, gfx.BLUE)
    if message != nil && message != ""
      gfx.text(2, 10, message, color, 1, gfx.BLACK)
    else
      var y = 10
      var n = 0
      while self.scroll + n < size(self.lines) && n < 14
        gfx.text(1, y, self.lines[self.scroll + n], gfx.WHITE, 1, gfx.BLACK)
        y += 8
        n += 1
      end
    end
    gfx.flush()
  end

  def load_page(index)
    if index < 0
      index = 0
    end
    if index >= self.page_count
      index = self.page_count - 1
    end
    self.page = index
    self.image_index = 0
    self.scroll = 0
    self._draw("Reading page...", gfx.YELLOW)

    self.page_info = viewpdf.page(self.page)
    if self.page_info["ok"] == 0
      self.lines = []
      self._draw("Cannot read page", gfx.RED)
      return false
    end
    if self.page_info["encrypted"] != 0
      self.lines = []
      self._draw("PDF is encrypted", gfx.RED)
      return false
    end

    var text = self.page_info["text"]
    self.lines = self._format(text)
    if size(self.lines) == 0 || (size(self.lines) == 1 && self.lines[0] == "")
      if self.page_info["images"] > 0
        self.lines = [
          "",
          "  IMAGE PAGE",
          "",
          "  I - show image",
          "  Left/Right - page"
        ]
      else
        self.lines = [
          "",
          "  NO TEXT LAYER",
          "",
          "Vector PDF pages are",
          "not rasterized by this",
          "lightweight viewer."
        ]
      end
    end
    self._draw(nil, gfx.WHITE)
    return true
  end

  def show_image()
    if self.page_info == nil || self.page_info["images"] <= 0
      return
    end
    var ok = viewpdf.show_image(self.page, self.image_index)
    if ok
      input.wait()
      viewpdf.dismiss_image()
      self.image_index += 1
      if self.image_index >= self.page_info["images"]
        self.image_index = 0
      end
      self._draw(nil, gfx.WHITE)
    else
      self._draw("Image format unsupported", gfx.RED)
      delay(900)
      self._draw(nil, gfx.WHITE)
    end
  end

  def handle_key(e)
    var key = e["key"]
    if key == input.ESC
      return false
    elif key == input.UP
      if self.scroll > 0
        self.scroll -= 1
        self._draw(nil, gfx.WHITE)
      end
    elif key == input.DOWN
      if self.scroll + 14 < size(self.lines)
        self.scroll += 1
        self._draw(nil, gfx.WHITE)
      end
    elif key == input.PGUP
      self.scroll -= 13
      if self.scroll < 0
        self.scroll = 0
      end
      self._draw(nil, gfx.WHITE)
    elif key == input.PGDN
      self.scroll += 13
      var limit = size(self.lines) - 14
      if limit < 0
        limit = 0
      end
      if self.scroll > limit
        self.scroll = limit
      end
      self._draw(nil, gfx.WHITE)
    elif key == input.LEFT
      if self.page > 0
        self.load_page(self.page - 1)
      end
    elif key == input.RIGHT || key == input.ENTER || key == input.SPACE
      if self.page + 1 < self.page_count
        self.load_page(self.page + 1)
      end
    elif key == input.HOME
      self.scroll = 0
      self._draw(nil, gfx.WHITE)
    elif key == input.END
      self.scroll = size(self.lines) - 14
      if self.scroll < 0
        self.scroll = 0
      end
      self._draw(nil, gfx.WHITE)
    elif e["code"] == 105 || e["code"] == 73 || e["code"] == 248 || e["code"] == 232
      self.show_image()
    end
    return true
  end

  def view()
    if !fs.exists(self.path)
      print("view: file not found: " + self.path + "\n")
      return false
    end

    screen.clear()
    screen.print("Opening PDF...\n", screen.YELLOW)
    self.page_count = viewpdf.open(self.path)
    if self.page_count <= 0
      screen.print("view: cannot read PDF\n", screen.RED)
      viewpdf.close()
      return false
    end

    gfx.begin()
    input.begin()
    input.flush()
    self.load_page(0)

    # For an image-only first page show it immediately. Any key returns
    # to the page, where I can show the image again.
    if self.page_info != nil && self.page_info["images"] > 0
      var text = self.page_info["text"]
      if size(text) == 0
        self.show_image()
      end
    end

    var running = true
    while running
      var e = input.wait()
      if e != nil
        running = self.handle_key(e)
      end
    end

    input.close()
    gfx.close()
    viewpdf.close()
    self.closed = true
    return true
  end

  def close()
    if !self.closed
      input.close()
      gfx.close()
      viewpdf.close()
      self.closed = true
    end
  end
end

def pdf_view(filename)
  var viewer = PDFViewer(filename)
  viewer.view()
end

# Вызов из CLI: view file.pdf или pdf file.pdf
if arg != nil && size(arg) > 0
  var name = PDFViewer("")._trim(arg)
  if size(name) > 1 && name[0] == "\"" && name[size(name) - 1] == "\""
    var unquoted = ""
    var q = 1
    while q < size(name) - 1
      unquoted += name[q]
      q += 1
    end
    name = unquoted
  end
  pdf_view(name)
end
