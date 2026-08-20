require 'rails_helper'

RSpec.describe AutomationRules::ContactActionService do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:rule) do
    create(:automation_rule, account: account, event_name: 'contact_created', conditions: [],
                             actions: [{ action_name: 'add_label', action_params: %w[new-contact lead] }])
  end

  describe '#perform' do
    it 'adds the configured labels to the contact' do
      described_class.new(rule, account, contact).perform

      expect(contact.reload.label_list).to include('new-contact', 'lead')
    end

    it 'does not duplicate a label already present on the contact' do
      contact.add_labels(['lead'])

      described_class.new(rule, account, contact).perform

      expect(contact.reload.label_list.count('lead')).to eq(1)
    end
  end
end
