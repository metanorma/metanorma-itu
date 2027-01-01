# frozen_string_literal: true

require "spec_helper"
require "metanorma/itu/docx/pictures"

RSpec.describe Metanorma::Itu::Docx::Pictures do
  let(:picture) do
    File.expand_path(
      "../../../../lib/metanorma/itu/presentation/html/" \
      "International_Telecommunication_Union_Logo.png", __dir__,
    )
  end
  let(:context) { Struct.new(:text_width).new(6000) }
  let(:pictures) { described_class.new(context, 9000) }

  it "converts explicit pixel sizes to EMU" do
    expect(pictures.size(picture, "200", "100"))
      .to eq [200 * 9525, 100 * 9525]
  end

  it "follows the picture's shape when a side is auto" do
    intrinsic = Metanorma::Image.dimensions(picture)
    height = (100 * intrinsic.height / intrinsic.width).floor
    expect(pictures.size(picture, "100", "auto"))
      .to eq [100 * 9525, height * 9525]
  end

  it "scales a picture down to the page and caption height" do
    small = described_class.new(Struct.new(:text_width).new(1500), 1500)
    expect(small.size(picture, "200", "100"))
      .to eq [100 * 9525, 50 * 9525]
  end
end
