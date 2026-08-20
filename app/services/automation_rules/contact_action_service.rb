class AutomationRules::ContactActionService
  def initialize(rule, account, contact)
    @rule = rule
    @account = account
    @contact = contact
    Current.executed_by = rule
  end

  def perform
    @rule.actions.each do |action|
      action = action.with_indifferent_access
      send(action[:action_name], action[:action_params])
    rescue StandardError => e
      ChatwootExceptionTracker.new(e, account: @account).capture_exception
    end
  ensure
    Current.reset
  end

  private

  def add_label(labels)
    @contact.reload.add_labels(labels)
  end
end
