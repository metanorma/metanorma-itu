# frozen_string_literal: true

require "spec_helper"

require "kaleidl"

RSpec.describe "the ITU LADL label-style profile" do
  it "loads and carries its style name" do
    path = File.expand_path("../../lib/metanorma/itu/label_style.lml", __dir__)
    profile = Kaleidl.load_profile(path).to_h
    style = profile["instances"].find { |i| i["type"] == "LabelStyle" }
    expect(style["properties"]["name"]).to eq("Itu Label Style")
  end
end
