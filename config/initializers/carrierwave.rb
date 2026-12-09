CarrierWave.configure do |config|
  config.storage = (ENV['CARRIERWAVE_STORAGE'] || :file).to_sym
end

if Rails.env.test?
  CarrierWave.configure do |config|
    config.enable_processing = false
    # Keep test uploads out of public/uploads, where a development
    # checkout holds real files under the same ids.
    config.root = Rails.root.join('tmp', 'test-uploads')
  end
end
