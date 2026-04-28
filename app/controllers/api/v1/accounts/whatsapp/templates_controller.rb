class Api::V1::Accounts::Whatsapp::TemplatesController < Api::V1::Accounts::BaseController
  before_action :fetch_inbox

  # GET /api/v1/accounts/:account_id/whatsapp/templates?inbox_id=X
  def index
    render json: { templates: whatsapp_channel.message_templates || [] }
  end

  # POST /api/v1/accounts/:account_id/whatsapp/templates
  def create
    raise ActiveRecord::RecordNotFound unless gupshup_channel?

    result = whatsapp_channel.provider_service.create_template(template_create_params)
    render json: { success: true, template: result }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # PUT /api/v1/accounts/:account_id/whatsapp/templates/:id
  def update
    raise ActiveRecord::RecordNotFound unless gupshup_channel?

    result = whatsapp_channel.provider_service.update_template(params[:id], template_update_params)
    render json: { success: true, template: result }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # DELETE /api/v1/accounts/:account_id/whatsapp/templates/:id
  def destroy
    raise ActiveRecord::RecordNotFound unless gupshup_channel?

    whatsapp_channel.provider_service.delete_template(params[:element_name], params[:id])
    render json: { success: true }
  rescue StandardError => e
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # POST /api/v1/accounts/:account_id/whatsapp/templates/sync
  def sync
    raise ActiveRecord::RecordNotFound unless whatsapp_channel?

    Channels::Whatsapp::TemplatesSyncJob.perform_later(whatsapp_channel)
    render json: { success: true, message: 'Template sync initiated' }
  end

  private

  def fetch_inbox
    @inbox = Current.account.inboxes.find(params[:inbox_id])
  end

  def whatsapp_channel
    @whatsapp_channel ||= @inbox.channel
  end

  def gupshup_channel?
    whatsapp_channel&.whatsapp? && whatsapp_channel.provider == 'gupshup'
  end

  def template_create_params
    permitted = params.permit(
      :elementName, :languageCode, :category, :templateType,
      :content, :vertical, :example, :enableSample,
      :header, :footer, :buttons, :exampleHeader,
      :exampleMedia, :mediaUrl, :mediaId,
      :allowTemplateCategoryChange, :addSecurityRecommendation,
      :codeExpirationMinutes
    )
    permitted.to_h.symbolize_keys
  end

  def template_update_params
    permitted = params.permit(
      :content, :templateType, :category, :example,
      :enableSample, :header, :footer, :buttons,
      :mediaUrl, :exampleMedia, :mediaId
    )
    permitted.to_h.symbolize_keys
  end
end