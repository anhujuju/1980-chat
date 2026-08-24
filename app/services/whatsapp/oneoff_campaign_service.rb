class Whatsapp::OneoffCampaignService
  pattr_initialize [:campaign!]

  def perform
    validate_campaign!
    process_audience(extract_audience_labels)
    campaign.completed!
  end

  private

  delegate :inbox, to: :campaign
  delegate :channel, to: :inbox

  def validate_campaign_type!
    raise "Invalid campaign #{campaign.id}" unless whatsapp_campaign? && campaign.one_off?
  end

  def whatsapp_campaign?
    campaign.inbox.inbox_type == 'Whatsapp'
  end

  def validate_campaign_status!
    raise 'Completed Campaign' if campaign.completed?
  end

  def validate_provider!
    return if %w[whatsapp_cloud gupshup].include?(channel.provider)

    raise 'WhatsApp Cloud or Gupshup provider required'
  end

  def validate_feature_flag!
    raise 'WhatsApp campaigns feature not enabled' unless campaign.account.feature_enabled?(:whatsapp_campaign)
  end

  def validate_campaign!
    validate_campaign_type!
    validate_campaign_status!
    validate_provider!
    validate_feature_flag!
  end

  def extract_audience_labels
    audience_label_ids = campaign.audience.select { |audience| audience['type'] == 'Label' }.pluck('id')
    campaign.account.labels.where(id: audience_label_ids).pluck(:title)
  end

  def process_contact(contact)
    Rails.logger.info "Processing contact: #{contact.name} (#{contact.phone_number})"

    recipient = recipient_for(contact)
    return log_missing_recipient(contact) if recipient.blank?

    delivery = build_delivery(contact, recipient)
    processed_template_params = processed_template_params_for(contact, delivery)
    return if processed_template_params.nil?

    send_whatsapp_template_message(
      to: recipient,
      template_params: processed_template_params,
      delivery: delivery
    )
  rescue StandardError => e
    delivery&.mark_failed!(e.message)
    Rails.logger.error "Failed to send WhatsApp campaign message to #{recipient}: #{e.message}"
  end

  def log_missing_recipient(contact)
    Rails.logger.info "Skipping contact #{contact.name} - no WhatsApp identifier"
  end

  def processed_template_params_for(contact, delivery)
    if campaign.template_params.blank?
      fail_delivery(
        delivery,
        contact,
        'No template parameters were found for the campaign',
        log_message: 'no template_params found for WhatsApp campaign'
      )
      return
    end

    process_liquid_template_params(contact).tap do |params|
      fail_delivery(delivery, contact, 'Template variables could not be resolved for this contact') if params.nil?
    end
  end

  def fail_delivery(delivery, contact, message, log_message: message)
    Rails.logger.error "Skipping contact #{contact.name} - #{log_message}"
    delivery.mark_failed!(message)
  end

  def process_audience(audience_labels)
    contacts = campaign.account.contacts.tagged_with(audience_labels, any: true)
    Rails.logger.info "Processing #{contacts.count} contacts for campaign #{campaign.id}"

    contacts.each { |contact| process_contact(contact) }

    Rails.logger.info "Campaign #{campaign.id} processing completed"
  end

  def process_liquid_template_params(contact)
    liquid_processor = Whatsapp::LiquidTemplateProcessorService.new(campaign: campaign, contact: contact)
    processed_template_params = liquid_processor.process_template_params(campaign.template_params)

    Rails.logger.info "Skipping contact #{contact.name} - liquid variables resolved to blank values" if processed_template_params.nil?

    processed_template_params
  rescue StandardError => e
    Rails.logger.error "Failed to process liquid template params for contact #{contact.name}: #{e.message}"
    nil
  end

  def send_whatsapp_template_message(to:, template_params:, delivery:)
    processor = Whatsapp::TemplateProcessorService.new(channel: channel, template_params: template_params)
    name, namespace, lang_code, processed_parameters = processor.call

    if name.blank?
      delivery.mark_failed!('Template not found or invalid template name')
      return
    end

    provider_id = channel.send_template(to, {
                                          name: name,
                                          namespace: namespace,
                                          lang_code: lang_code,
                                          parameters: processed_parameters
                                        }, nil)
    provider_id.present? ? delivery.mark_sent!(provider_id: provider_id) : delivery.mark_failed!('Provider did not return a message id')
  end

  def recipient_for(contact)
    contact.contact_inboxes.find_by(inbox_id: inbox.id)&.source_id.presence || contact.phone_number.presence
  end

  def build_delivery(contact, recipient)
    return if recipient.blank?

    campaign.campaign_deliveries.find_or_create_by!(recipient: recipient) do |delivery|
      delivery.account = campaign.account
      delivery.inbox = inbox
      delivery.contact = contact
    end
  end
end
