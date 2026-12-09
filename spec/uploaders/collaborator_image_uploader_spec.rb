require 'rails_helper'

describe CollaboratorImageUploader do
  let(:source) { Rails.root.join('tmp', 'collaborator-spec.png').to_s }
  let(:uploader) { described_class.new(Collaborator.new(id: 999_999), :image) }

  around do |example|
    described_class.enable_processing = true
    example.run
  ensure
    described_class.enable_processing = false
    FileUtils.rm_rf(File.dirname(uploader.path)) if uploader.path
    FileUtils.rm_f(source)
  end

  it 'makes the corners of the corner_cut version transparent' do
    Magick::Image.new(800, 600) { |info| info.background_color = 'blue' }.write(source)

    uploader.cache!(File.open(source))
    cut = Magick::Image.read(uploader.corner_cut.path).first

    expect([cut.columns, cut.rows]).to eq [640, 400]
    expect(cut.pixel_color(0, 0).alpha).to eq 0
    expect(cut.pixel_color(320, 200).alpha).to eq Magick::QuantumRange
  end
end
