class DeviseOverrides::SessionsController < DeviseTokenAuth::SessionsController
  # Prevent session parameter from being passed
  # Unpermitted parameter: session
  wrap_parameters format: []
  before_action :process_sso_auth_token, only: [:create]

  def new
    redirect_to login_page_url(error: 'access-denied')
  end

  def create
    return handle_mfa_verification if mfa_verification_request?
    return handle_sso_authentication if sso_authentication_request?

    user = find_user_for_authentication
    return render_active_session_exists if user && active_session_exists?(user) && !force_session_transfer?
    return handle_mfa_required(user) if user&.mfa_enabled?

    # Only proceed with standard authentication if no MFA is required
    super
  end

  def render_create_success
    render partial: 'devise/auth', formats: [:json], locals: { resource: @resource }
  end

  private

  def create_and_assign_token
    @resource.with_lock do
      @token = @resource.create_token
      keep_only_current_session_token!
      @resource.save!
    end
  end

  def find_user_for_authentication
    return nil unless params[:email].present? && params[:password].present?

    normalized_email = params[:email].strip.downcase
    user = User.from_email(normalized_email)
    return nil unless user&.valid_password?(params[:password])
    return nil unless user.active_for_authentication?

    user
  end

  def mfa_verification_request?
    params[:mfa_token].present?
  end

  def sso_authentication_request?
    params[:sso_auth_token].present? && @resource.present?
  end

  def handle_sso_authentication
    return render_active_session_exists if active_session_exists?(@resource) && !force_session_transfer?

    authenticate_resource_with_sso_token
    yield @resource if block_given?
    render_create_success
  end

  def login_page_url(error: nil)
    frontend_url = ENV.fetch('FRONTEND_URL', nil)

    "#{frontend_url}/app/login?error=#{error}"
  end

  def authenticate_resource_with_sso_token
    @resource.with_lock do
      @token = @resource.create_token
      keep_only_current_session_token!
      @resource.save!
    end

    sign_in(:user, @resource, store: false, bypass: false)
    # invalidate the token after the user is signed in
    @resource.invalidate_sso_auth_token(params[:sso_auth_token])
  end

  def process_sso_auth_token
    return if params[:email].blank?

    user = User.from_email(params[:email])
    @resource = user if user&.valid_sso_auth_token?(params[:sso_auth_token])
  end

  def handle_mfa_required(user)
    render json: {
      mfa_required: true,
      mfa_token: Mfa::TokenService.new(user: user).generate_token
    }, status: :partial_content
  end

  def handle_mfa_verification
    user = Mfa::TokenService.new(token: params[:mfa_token]).verify_token
    return render_mfa_error('errors.mfa.invalid_token', :unauthorized) unless user

    authenticated = Mfa::AuthenticationService.new(
      user: user,
      otp_code: params[:otp_code],
      backup_code: params[:backup_code]
    ).authenticate

    return render_mfa_error('errors.mfa.invalid_code') unless authenticated
    return render_active_session_exists if active_session_exists?(user) && !force_session_transfer?

    sign_in_mfa_user(user)
  end

  def sign_in_mfa_user(user)
    @resource = user
    @resource.with_lock do
      @token = @resource.create_token
      keep_only_current_session_token!
      @resource.save!
    end

    sign_in(:user, @resource, store: false, bypass: false)
    render_create_success
  end

  def keep_only_current_session_token!
    return if @resource.blank? || @token.blank?

    current_token = @resource.tokens[@token.client]
    @resource.tokens = current_token.present? ? { @token.client => current_token } : {}
  end

  def active_session_exists?(user)
    active_tokens(user).any?
  end

  def active_tokens(user)
    tokens = user.tokens || {}
    tokens.select do |_client, token_data|
      expiry = token_data['expiry'] || token_data[:expiry]
      expiry.present? && Time.zone.at(expiry.to_i).future?
    end
  end

  def force_session_transfer?
    ActiveModel::Type::Boolean.new.cast(params[:force_session_transfer])
  end

  def render_active_session_exists
    render json: {
      error: 'active_session_exists',
      message: 'Esta cuenta ya tiene una sesion activa en otro dispositivo.'
    }, status: :conflict
  end

  def render_mfa_error(message_key, status = :bad_request)
    render json: { error: I18n.t(message_key) }, status: status
  end
end

DeviseOverrides::SessionsController.prepend_mod_with('DeviseOverrides::SessionsController')
