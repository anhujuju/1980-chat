# frozen_string_literal: true

class ViteAssetsController < ActionController::Base
  ASSET_DIR = Rails.root.join('public/vite/assets')

  def show
    requested_path = normalized_path(params[:path])
    return head :not_found if requested_path.blank?

    direct_asset = direct_asset(requested_path)
    return send_file direct_asset, disposition: 'inline' if direct_asset

    asset = matching_asset(requested_path)
    return head :not_found unless asset

    redirect_to "/vite/assets/#{File.basename(asset)}", status: :moved_permanently
  end

  private

  def normalized_path(path)
    normalized = path.to_s.sub(%r{\A/+}, '')
    normalized = normalized.sub(%r{\Avite/assets/}, '')
    return if normalized.blank? || normalized.include?('..') || normalized.include?('\\')

    normalized
  end

  def matching_asset(path)
    return if File.extname(path).present?

    Dir.glob(ASSET_DIR.join("#{path}.*").to_s).find { |candidate| File.file?(candidate) && !candidate.include?('.gz') }
  end

  def direct_asset(path)
    direct_path = ASSET_DIR.join(path).to_s
    return direct_path if File.file?(direct_path)
  end
end
