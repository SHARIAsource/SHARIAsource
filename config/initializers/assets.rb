# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = '1.0'

# Add additional assets to the asset load path.
# Rails.application.config.assets.paths << Emoji.images_path
# Add Yarn node_modules folder to the asset load path.
Rails.application.config.assets.paths << Rails.root.join('node_modules')

# Precompile additional assets.
# application.js, application.css, and all non-JS/CSS in the app/assets
# folder are already added.
# Rails.application.config.assets.precompile += %w( admin.js admin.css )

# Commented out after Rails 6.0 upgrade
Rails.application.config.assets.precompile += %w( vendor/modernizr.js admin.js admin.css mce_custom.css)

# font-awesome-sass 4 adds a Regexp to the precompile list, and Sprockets 4
# takes only names (https://github.com/rails/sprockets/issues/632). The
# gem's initializer runs after this file, so take the entry out once every
# initializer has run. The stylesheet that names the font files links
# them, so the fonts are still compiled.
Rails.application.config.after_initialize do |app|
  app.config.assets.precompile.delete_if { |entry| entry.is_a?(Regexp) }
end
