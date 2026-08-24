# frozen_string_literal: true

# Vite without vite-plugin-ruby emits manifest keys and asset paths in a shape
# that vite_ruby does not always expect. This compatibility patch normalizes
# entrypoint keys and guarantees assets are emitted as /vite/assets/..., never
# /vite/vite/assets/....
ViteRuby::Manifest.class_eval do
  private

  def load_manifest
    files = config.manifest_paths
    manifest = files.map { |path| JSON.parse(path.read) }.inject({}, &:merge)

    source_dir = config.source_code_dir
    remapped = {}
    manifest.each do |key, entry|
      next unless entry.is_a?(Hash) && entry['file']

      remapped[key.sub("#{source_dir}/", '')] = entry if key.start_with?("#{source_dir}/")
    end
    manifest.merge!(remapped)

    resolve_references(manifest)

    manifest
  end

  def prefix_vite_asset(path)
    return nil if path.nil?

    output_dir = config.public_output_dir || 'vite'
    stripped = strip_repeated_vite_prefix(path, output_dir)
    origin = normalized_vite_origin

    origin ? "#{origin}/#{output_dir}/#{stripped}" : "/#{output_dir}/#{stripped}"
  end

  def prefix_asset_with_host(path)
    return nil if path.nil?

    output_dir = config.public_output_dir || 'vite'
    stripped = strip_repeated_vite_prefix(path, output_dir)
    origin = normalized_vite_origin || normalized_asset_host

    origin ? "#{origin}/#{output_dir}/#{stripped}" : "/#{output_dir}/#{stripped}"
  end

  def strip_repeated_vite_prefix(path, output_dir)
    stripped = path.to_s.sub(%r{\A/+}, '')
    output_prefix = "#{output_dir}/"
    stripped = stripped.delete_prefix(output_prefix) while stripped.start_with?(output_prefix)
    stripped
  end

  def normalized_vite_origin
    normalize_asset_origin(vite_asset_origin)
  end

  def normalized_asset_host
    normalize_asset_origin(config.asset_host)
  end

  def normalize_asset_origin(origin)
    return nil if origin.blank?

    output_dir = config.public_output_dir || 'vite'
    origin.to_s.sub(%r{/#{Regexp.escape(output_dir)}/*\z}, '').sub(%r{/*\z}, '')
  end

  def resolve_references(manifest)
    manifest.each_value do |entry|
      next unless entry.is_a?(Hash)

      entry['file'] = prefix_vite_asset(entry['file']) if entry['file']
      %w[css assets].each do |key|
        entry[key] = entry[key].map { |path| prefix_vite_asset(path) } if entry[key]
      end
      entry['imports']&.map! { |name| manifest.fetch(name) { name } }
    end
  end
end

Rails.configuration.after_initialize do
  if ViteRuby.config.manifest_paths.any?
    ViteRuby.instance.manifest.refresh
    sample = ViteRuby.instance.manifest.send(:lookup, 'dashboard', type: :javascript)
    if sample
      Rails.logger.info "[VITE PATCH] Dashboard entry file: #{sample['file']}"
      css = sample['css']
      Rails.logger.info "[VITE PATCH] Dashboard CSS: #{css&.first(3).inspect}" if css.present?
    else
      Rails.logger.warn '[VITE PATCH] Dashboard entry NOT found in manifest'
    end
  else
    Rails.logger.warn '[VITE PATCH] No manifest paths found'
  end
end
