require 'rails_helper'

RSpec.describe 'WhatsApp Templates API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:channel) do
    create(
      :channel_whatsapp,
      account: account,
      provider: 'whatsapp_cloud',
      validate_provider_config: false,
      sync_templates: false
    )
  end
  let(:inbox) { channel.inbox }
  let(:provider_service) do
    instance_double(
      Whatsapp::Providers::WhatsappCloudService,
      create_template: { 'id' => 'template-id', 'status' => 'PENDING' }
    )
  end

  before do
    webhook_setup_service = instance_double(Whatsapp::WebhookSetupService, perform: true)
    allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(webhook_setup_service)
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider_service)
  end

  describe 'POST /api/v1/accounts/:account_id/whatsapp/templates' do
    let(:params) do
      {
        inbox_id: inbox.id,
        elementName: 'confirmacion_pedido',
        languageCode: 'es',
        category: 'UTILITY',
        templateType: 'TEXT',
        content: 'Hola {{1}}, tu pedido fue confirmado.',
        example: 'Juan',
        buttons: [{ type: 'URL', text: 'Ver pedido', url: 'https://example.com/{{1}}', example: ['1234'] }]
      }
    end

    it 'creates a Meta Cloud template for an administrator' do
      post "/api/v1/accounts/#{account.id}/whatsapp/templates",
           params: params,
           headers: admin.create_new_auth_token,
           as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body).to include('success' => true)
      expect(provider_service).to have_received(:create_template).with(
        hash_including(
          elementName: 'confirmacion_pedido',
          buttons: [hash_including('type' => 'URL', 'example' => ['1234'])]
        )
      )
    end

    it 'does not allow an agent to create templates' do
      post "/api/v1/accounts/#{account.id}/whatsapp/templates",
           params: params,
           headers: agent.create_new_auth_token,
           as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(provider_service).not_to have_received(:create_template)
    end
  end
end
