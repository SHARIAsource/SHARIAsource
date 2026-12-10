require 'rails_helper'

# Each uploader takes only the file extensions on its list. CarrierWave
# checks the name of a new upload, so a file stored before the lists took
# effect stays valid. See #91.
RSpec.describe 'Upload extension lists' do
  let(:dir) { Dir.mktmpdir }

  after do
    FileUtils.rm_rf(dir)
    FileUtils.rm_rf(CarrierWave::Uploader::Base.root)
  end

  # A form upload with the given name. The check reads only the name.
  def upload(name)
    path = File.join(dir, name)
    File.write(path, 'example bytes')
    Rack::Test::UploadedFile.new(path)
  end

  images = %w(png jpg jpeg gif)
  {
    PdfUploader => %w(pdf),
    ImageUploader => images,
    PageImageUploader => images,
    CollaboratorImageUploader => images,
    AttachedFileUploader => images
  }.each do |uploader, extensions|
    describe uploader do
      it 'refuses a file whose extension is not on its list' do
        expect { uploader.new.cache!(upload('page.html')) }
          .to raise_error(CarrierWave::IntegrityError, /not allowed to upload "html" files/)
      end

      (extensions + extensions.map(&:upcase)).each do |extension|
        it "takes a .#{extension} file" do
          expect { uploader.new.cache!(upload("example.#{extension}")) }.not_to raise_error
        end
      end
    end
  end

  it 'makes a record with a refused upload invalid, with the reason on the field' do
    user = build(:user, avatar: upload('portrait.html'))

    expect(user).not_to be_valid
    expect(user.errors[:avatar]).to eq ['You are not allowed to upload "html" files, allowed types: png, jpg, jpeg, gif']
  end

  it 'saves a record whose stored file has an extension off the list when no new file comes' do
    attached = AttachedFile.new(user: create(:user), token: 'example-token')
    attached.save!(validate: false)
    attached.update_column(:file, 'notes.pdf')
    attached.reload
    FileUtils.mkdir_p(File.dirname(attached.file.path))
    File.write(attached.file.path, 'stored before the list took effect')

    attached.token = 'another-token'
    expect(attached.save).to be true
    expect(attached.reload.file.identifier).to eq 'notes.pdf'
  end
end
