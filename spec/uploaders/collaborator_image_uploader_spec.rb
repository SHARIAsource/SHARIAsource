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

  # The image and its copy are stored under the upload's name with a .png
  # extension. CarrierWave 3 warns, once per uploader class, when the name
  # is missing after the file is stored. See #165.
  it 'stores the image under a .png name and logs no warning', :aggregate_failures do
    jpeg = Rails.root.join('tmp', 'collaborator-spec.jpg').to_s
    Magick::Image.new(800, 600) { |info| info.background_color = 'blue' }.write(jpeg)
    described_class.filename_safeguard_checked = false

    expect { uploader.store!(File.open(jpeg)) }.not_to output(/WARNING/).to_stderr
    expect(uploader.identifier).to eq 'collaborator-spec.png'
    expect(File.basename(uploader.path)).to eq 'collaborator-spec.png'
    expect(File.basename(uploader.corner_cut.path)).to eq 'corner_cut_collaborator-spec.png'
  ensure
    FileUtils.rm_f(jpeg)
  end
end
