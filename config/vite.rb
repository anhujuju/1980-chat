# frozen_string_literal: true

# Force public_output_dir to 'vite' in production.
# When RACK_ENV is not set, vite_ruby defaults to 'development' mode,
# which uses 'vite-dev' as the output directory. This ensures production
# always looks for assets in the correct 'public/vite' directory.
ViteRuby.configure(
  public_output_dir: 'vite',
  host: ENV.fetch('VITE_DEV_SERVER_HOST', 'localhost')
)
