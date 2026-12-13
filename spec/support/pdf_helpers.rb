# Reads a rendered PDF back as text, so specs can check what a document says.
module PdfHelpers
  def pdf_reader(pdf) = PDF::Reader.new(StringIO.new(pdf))
  def pdf_pages(pdf) = pdf_reader(pdf).pages.map(&:text)
  def pdf_text(pdf) = pdf_pages(pdf).join("\n")
end

RSpec.configure { |config| config.include PdfHelpers }
