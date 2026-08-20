<script>
import { login } from '../../api/auth';
import { mapGetters } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { required, email } from '@vuelidate/validators';
import { useVuelidate } from '@vuelidate/core';
import { SESSION_STORAGE_KEYS } from 'dashboard/constants/sessionStorage';
import SessionStorage from 'shared/helpers/sessionStorage';
import { useBranding } from 'shared/composables/useBranding';

import loginBgImage from 'assets/images/auth/auth--bg-gradient.png';
import loginLogoImage from 'assets/images/auth/auth--logo.png';
import loginRobotImage from 'assets/images/auth/auth--robot.png';

import GoogleOAuthButton from '../../components/GoogleOauth/Button.vue';
import Spinner from 'shared/components/Spinner.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import MfaVerification from 'dashboard/components/auth/MfaVerification.vue';

const ERROR_MESSAGES = {
  'no-account-found': 'LOGIN.OAUTH.NO_ACCOUNT_FOUND',
  'business-account-only': 'LOGIN.OAUTH.BUSINESS_ACCOUNTS_ONLY',
  'saml-authentication-failed': 'LOGIN.SAML.API.ERROR_MESSAGE',
  'saml-not-enabled': 'LOGIN.SAML.API.ERROR_MESSAGE',
};

const IMPERSONATION_URL_SEARCH_KEY = 'impersonation';

export default {
  components: {
    GoogleOAuthButton,
    Spinner,
    MfaVerification,
    Icon,
  },
  props: {
    ssoAuthToken: { type: String, default: '' },
    ssoAccountId: { type: String, default: '' },
    ssoConversationId: { type: String, default: '' },
    email: { type: String, default: '' },
    authError: { type: String, default: '' },
  },
  setup() {
    const { replaceInstallationName } = useBranding();
    return {
      replaceInstallationName,
      v$: useVuelidate(),
    };
  },
  data() {
    return {
      loginBgImage,
      loginLogoImage,
      loginRobotImage,
      credentials: {
        email: '',
        password: '',
      },
      loginApi: {
        message: '',
        showLoading: false,
        hasErrored: false,
      },
      error: '',
      mfaRequired: false,
      mfaToken: null,
      forceMfaSessionTransfer: false,
      showSessionConflict: false,
      sessionConflictMessage: '',
      sessionConflictTitle: 'Sesion activa en otro dispositivo',
      sessionConflictSuffix:
        'Solo puedes usar esta cuenta en un dispositivo a la vez.',
      sessionConflictCancelLabel: 'Cerrar sesion',
      sessionConflictTransferLabel: 'Transferir dispositivo',
      showPassword: false,
    };
  },
  validations() {
    return {
      credentials: {
        password: { required },
        email: { required, email },
      },
    };
  },
  computed: {
    ...mapGetters({ globalConfig: 'globalConfig/get' }),
    allowedLoginMethods() {
      return window.chatwootConfig.allowedLoginMethods || ['email'];
    },
    showGoogleOAuth() {
      return (
        this.allowedLoginMethods.includes('google_oauth') &&
        Boolean(window.chatwootConfig.googleOAuthClientId)
      );
    },
    showSignupLink() {
      return window.chatwootConfig.signupEnabled === 'true';
    },
    showSamlLogin() {
      return this.allowedLoginMethods.includes('saml');
    },
  },
  created() {
    if (this.ssoAuthToken) {
      this.submitLogin();
    }
    if (this.authError) {
      const messageKey = ERROR_MESSAGES[this.authError] ?? 'LOGIN.API.UNAUTH';
      const translatedMessage = this.getTranslatedMessage(messageKey);
      useAlert(translatedMessage);
      this.requestIdleCallbackPolyfill(() => {
        const { query } = this.$route;
        this.$router.replace({ query: { ...query, error: undefined } });
      });
    }
  },
  methods: {
    getTranslatedMessage(key) {
      switch (key) {
        case 'LOGIN.OAUTH.NO_ACCOUNT_FOUND':
          return this.$t('LOGIN.OAUTH.NO_ACCOUNT_FOUND');
        case 'LOGIN.OAUTH.BUSINESS_ACCOUNTS_ONLY':
          return this.$t('LOGIN.OAUTH.BUSINESS_ACCOUNTS_ONLY');
        case 'LOGIN.API.UNAUTH':
        default:
          return this.$t('LOGIN.API.UNAUTH');
      }
    },
    requestIdleCallbackPolyfill(callback) {
      if (window.requestIdleCallback) {
        window.requestIdleCallback(callback);
      } else {
        setTimeout(callback, 0);
      }
    },
    showAlertMessage(message) {
      this.loginApi.showLoading = false;
      this.loginApi.message = message;
      useAlert(this.loginApi.message);
    },
    handleImpersonation() {
      const urlParams = new URLSearchParams(window.location.search);
      const impersonation = urlParams.get(IMPERSONATION_URL_SEARCH_KEY);
      if (impersonation) {
        SessionStorage.set(SESSION_STORAGE_KEYS.IMPERSONATION_USER, true);
      }
    },
    submitLogin(forceSessionTransfer = false) {
      this.loginApi.hasErrored = false;
      this.loginApi.showLoading = true;
      this.showSessionConflict = false;

      const credentials = {
        email: this.email
          ? decodeURIComponent(this.email)
          : this.credentials.email,
        password: this.credentials.password,
        sso_auth_token: this.ssoAuthToken,
        ssoAccountId: this.ssoAccountId,
        ssoConversationId: this.ssoConversationId,
        force_session_transfer: forceSessionTransfer,
      };

      login(credentials)
        .then(result => {
          if (result?.sessionConflict) {
            this.loginApi.showLoading = false;
            this.showSessionConflict = true;
            this.sessionConflictMessage =
              result.message ||
              'Esta cuenta ya tiene una sesion activa en otro dispositivo.';
            return;
          }
          if (result?.mfaRequired) {
            this.loginApi.showLoading = false;
            this.mfaRequired = true;
            this.mfaToken = result.mfaToken;
            this.forceMfaSessionTransfer = forceSessionTransfer;
            return;
          }
          this.handleImpersonation();
          this.showAlertMessage(this.$t('LOGIN.API.SUCCESS_MESSAGE'));
        })
        .catch(response => {
          if (this.email) {
            window.location = '/app/login';
          }
          this.loginApi.hasErrored = true;
          this.showAlertMessage(
            response?.message || this.$t('LOGIN.API.UNAUTH')
          );
        });
    },
    transferSession() {
      this.submitLogin(true);
    },
    cancelSessionConflict() {
      this.loginApi.showLoading = false;
      this.showSessionConflict = false;
      this.credentials.password = '';
    },
    submitFormLogin() {
      if (this.v$.credentials.email.$invalid && !this.email) {
        this.showAlertMessage(this.$t('LOGIN.EMAIL.ERROR'));
        return;
      }
      this.submitLogin();
    },
    handleMfaVerified() {
      this.handleImpersonation();
      window.location = '/app';
    },
    handleMfaCancel() {
      this.mfaRequired = false;
      this.mfaToken = null;
      this.credentials.password = '';
    },
  },
};
</script>

<template>
  <!-- LAYER 0: Background -->
  <main class="lp">
    <img :src="loginBgImage" alt="" class="lp__bg" />

    <!-- LAYERS 1-4: Centered composition -->
    <div class="lp__wrapper">
      <!-- LAYER 2: Login card â€” glassmorphism -->
      <div class="lp__auth-stack">
        <div class="lp__logo">
          <img
            :src="loginLogoImage"
            alt="1980 TIC-CLOUD"
            class="lp__logo-img"
          />
        </div>

        <section
          class="lp__card"
          :class="{ 'lp__card--shake': loginApi.hasErrored }"
        >
          <!-- MFA -->
          <section v-if="mfaRequired" class="lp__mfa">
            <MfaVerification
              :mfa-token="mfaToken"
              :force-session-transfer="forceMfaSessionTransfer"
              @verified="handleMfaVerified"
              @cancel="handleMfaCancel"
            />
          </section>

          <!-- Login form -->
          <div v-else class="lp__form">
            <div v-if="!email">
              <!-- SSO button -->
              <div v-if="showSamlLogin" class="lp__sso-wrap">
                <router-link to="/app/login/sso" class="lp__btn-sso">
                  <Icon icon="i-lucide-lock-keyhole" class="size-4" />
                  <span>{{ $t('LOGIN.SAML.LABEL') }}</span>
                </router-link>
              </div>

              <!-- Google OAuth -->
              <GoogleOAuthButton v-if="showGoogleOAuth" class="lp__oauth" />

              <!-- Dotted divider with circle -->
              <div v-if="showGoogleOAuth || showSamlLogin" class="lp__divider">
                <span class="lp__divider-line" />
                <span class="lp__divider-dot" />
                <span class="lp__divider-line" />
              </div>

              <!-- Form -->
              <form class="lp__inputs" @submit.prevent="submitFormLogin">
                <div class="lp__input-group">
                  <label class="lp__label">{{ $t('LOGIN.EMAIL.LABEL') }}</label>
                  <input
                    v-model="credentials.email"
                    type="text"
                    name="email_address"
                    class="lp__field"
                    :placeholder="$t('LOGIN.EMAIL.PLACEHOLDER')"
                    data-testid="email_input"
                    :tabindex="1"
                    required
                    autocomplete="email"
                  />
                </div>

                <div class="lp__input-group">
                  <div class="lp__pw-row">
                    <label class="lp__label">{{
                      $t('LOGIN.PASSWORD.LABEL')
                    }}</label>
                    <router-link
                      v-if="!globalConfig.disableUserProfileUpdate"
                      to="auth/reset/password"
                      class="lp__forgot"
                      tabindex="4"
                    >
                      {{ $t('LOGIN.FORGOT_PASSWORD') }}
                    </router-link>
                  </div>
                  <div class="lp__pw-wrap">
                    <input
                      v-model="credentials.password"
                      :type="showPassword ? 'text' : 'password'"
                      name="password"
                      class="lp__field"
                      :placeholder="$t('LOGIN.PASSWORD.PLACEHOLDER')"
                      data-testid="password_input"
                      :tabindex="2"
                      required
                      autocomplete="current-password"
                    />
                    <button
                      type="button"
                      class="lp__eye"
                      :aria-label="
                        showPassword ? 'Hide password' : 'Show password'
                      "
                      @click="showPassword = !showPassword"
                    >
                      <Icon
                        :icon="
                          showPassword ? 'i-lucide-eye-off' : 'i-lucide-eye'
                        "
                        class="size-4"
                      />
                    </button>
                  </div>
                </div>

                <button
                  type="submit"
                  class="lp__btn-login"
                  data-testid="submit_button"
                  :tabindex="3"
                  :disabled="loginApi.showLoading"
                >
                  <span v-if="loginApi.showLoading" class="lp__spinner" />
                  <span v-else>{{ $t('LOGIN.SUBMIT') }}</span>
                </button>
              </form>

              <div v-if="showSessionConflict" class="lp__session-conflict">
                <p class="lp__session-title">
                  {{ sessionConflictTitle }}
                </p>
                <p class="lp__session-copy">
                  {{ sessionConflictMessage }} {{ sessionConflictSuffix }}
                </p>
                <div class="lp__session-actions">
                  <button
                    type="button"
                    class="lp__session-btn lp__session-btn--ghost"
                    @click="cancelSessionConflict"
                  >
                    {{ sessionConflictCancelLabel }}
                  </button>
                  <button
                    type="button"
                    class="lp__session-btn"
                    :disabled="loginApi.showLoading"
                    @click="transferSession"
                  >
                    {{ sessionConflictTransferLabel }}
                  </button>
                </div>
              </div>

              <!-- Signup -->
              <p v-if="showSignupLink" class="lp__signup">
                {{ $t('COMMON.OR') }}
                <router-link to="auth/signup" class="lp__signup-link">
                  {{ $t('LOGIN.CREATE_NEW_ACCOUNT') }}
                </router-link>
              </p>
            </div>

            <div v-else class="lp__loading">
              <Spinner color-scheme="primary" size="" />
            </div>
          </div>
        </section>
      </div>

      <!-- LAYER 4: Robot -->
      <img :src="loginRobotImage" alt="" class="lp__robot" />
    </div>
  </main>
</template>

<style lang="scss" scoped>
/* ==========================================================
   LOGIN PAGE â€” Glassmorphism overlapped composition
   z-index layers: bg(0) â†’ card(2) â†’ chat(3) â†’ robot(4) â†’ logo(10)
   ========================================================== */

/* --- PAGE --- */
.lp {
  position: relative;
  display: flex;
  align-items: center;
  justify-content: center;
  width: 100%;
  min-height: 100vh;
  overflow-x: clip;
  padding: clamp(24px, 6vh, 64px) 20px;
}

.lp__bg {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center;
  z-index: 0;
}

/* --- WRAPPER â€” positioning context for all layers --- */
.lp__wrapper {
  position: relative !important;
  width: 100%;
  max-width: 1040px;
  min-height: min(640px, calc(100vh - 48px));
  display: flex !important;
  align-items: center !important;
  justify-content: flex-start !important;
  z-index: 1;
}

.lp__auth-stack {
  position: relative;
  z-index: 6;
  width: min(320px, calc(100vw - 40px));
  margin-left: clamp(16px, 8vw, 88px);
  padding-top: 128px;
  display: flex;
  flex-direction: column;
  align-items: center;
}

/* --- LAYER 10: LOGO CARD --- */
.lp__logo {
  position: absolute !important;
  top: 6px !important;
  left: 50% !important;
  z-index: 1 !important;
  transform: translateX(-50%) !important;
  background: none !important;
  box-shadow: none !important;
  border-radius: 12px !important;
  padding: 0 !important;
  margin: 0 !important;
}

.lp__logo-img {
  width: min(242px, 70vw) !important;
  height: auto !important;
  display: block !important;
  border-radius: 14px !important;
  box-shadow: 0 10px 22px rgba(0, 0, 0, 0.22) !important;
}

/* --- LAYER 2: LOGIN CARD â€” glassmorphism --- */
.lp__card {
  position: relative !important;
  z-index: 3 !important;
  width: 100% !important;
  padding: 68px 28px 32px !important;
  border-radius: 28px !important;
  background: rgba(255, 255, 255, 0.07) !important;
  backdrop-filter: blur(20px) !important;
  -webkit-backdrop-filter: blur(20px) !important;
  border: 1px solid rgba(255, 255, 255, 0.14) !important;
  box-shadow: 0 8px 40px rgba(0, 0, 0, 0.35) !important;
  flex-shrink: 0 !important;
  right: auto !important;
  left: auto !important;
  margin: 0 !important;
}

:root.dark .lp__card {
  background: rgba(15, 23, 42, 0.4);
  border-color: rgba(255, 255, 255, 0.08);
}

.lp__card--shake {
  animation: wiggle 0.5s ease-in-out;
}

@keyframes wiggle {
  0%,
  100% {
    transform: translateX(0);
  }
  25% {
    transform: translateX(-6px);
  }
  75% {
    transform: translateX(6px);
  }
}

.lp__mfa {
  margin-top: 16px;
}

.lp__form {
  width: 100%;
}

.lp__session-conflict {
  margin-top: 16px;
  padding: 14px;
  border: 1px solid rgba(34, 211, 238, 0.28);
  border-radius: 16px;
  background: rgba(8, 21, 36, 0.84);
  color: #eef8ff;
}

.lp__session-title {
  margin: 0 0 6px;
  font-size: 0.92rem;
  font-weight: 700;
}

.lp__session-copy {
  margin: 0;
  color: rgba(238, 248, 255, 0.78);
  font-size: 0.82rem;
  line-height: 1.45;
}

.lp__session-actions {
  display: grid;
  grid-template-columns: 1fr;
  gap: 8px;
  margin-top: 12px;
}

.lp__session-btn {
  min-height: 38px;
  border: 0;
  border-radius: 12px;
  background: linear-gradient(135deg, #8b5cf6, #22d3ee);
  color: #fff;
  font-weight: 700;
  cursor: pointer;
}

.lp__session-btn--ghost {
  background: rgba(255, 255, 255, 0.1);
  color: rgba(238, 248, 255, 0.9);
}

/* --- SSO BUTTON --- */
.lp__sso-wrap {
  margin-bottom: 16px;
}

.lp__btn-sso {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 100%;
  padding: 10px 20px;
  border-radius: 50px;
  border: 1px solid rgba(255, 255, 255, 0.28);
  background: rgba(255, 255, 255, 0.12);
  color: #ffffff;
  font-size: 14px;
  gap: 8px;
  text-decoration: none;
  transition: background 0.2s;
  cursor: pointer;
}

.lp__btn-sso:hover {
  background: rgba(255, 255, 255, 0.2);
}

/* --- GOOGLE OAUTH override --- */
.lp__form :deep(.lp__oauth),
.lp__form :deep(a[href*='google']) {
  margin-bottom: 16px;
}

/* --- DIVIDER: dotted line with circle --- */
.lp__divider {
  display: flex;
  align-items: center;
  gap: 10px;
  margin: 16px 0;
}

.lp__divider-line {
  flex: 1;
  border-top: 1px dashed rgba(255, 255, 255, 0.22);
}

.lp__divider-dot {
  width: 8px;
  height: 8px;
  border-radius: 50%;
  border: 1.5px solid rgba(255, 255, 255, 0.35);
  flex-shrink: 0;
}

/* --- INPUTS --- */
.lp__inputs {
  display: flex;
  flex-direction: column;
  gap: 20px;
  margin-top: 20px;
}

.lp__input-group {
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.lp__label {
  font-size: 12px;
  color: rgba(255, 255, 255, 0.6);
  line-height: 1;
}

.lp__field {
  width: 100%;
  background: transparent !important;
  background-color: transparent !important;
  border: none !important;
  border-bottom: 1px solid rgba(255, 255, 255, 0.28) !important;
  color: #ffffff !important;
  font-size: 14px;
  padding: 8px 4px !important;
  outline: none !important;
  outline-offset: 0 !important;
  transition: border-color 0.2s;
  border-radius: 0 !important;
  box-shadow: none !important;
  -webkit-appearance: none;
  appearance: none;
}

.lp__field::placeholder {
  color: rgba(255, 255, 255, 0.3) !important;
}

.lp__field:focus {
  border-bottom-color: rgba(100, 180, 255, 0.8) !important;
  box-shadow: none !important;
  outline: none !important;
}

/* Password row: label + forgot link */
.lp__pw-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
}

.lp__forgot {
  font-size: 12px;
  color: rgba(120, 180, 255, 0.8);
  text-decoration: none;
  transition: color 0.2s;
}

.lp__forgot:hover {
  color: rgba(120, 180, 255, 1);
}

/* Password field wrapper with eye icon */
.lp__pw-wrap {
  position: relative;
}

.lp__pw-wrap .lp__field {
  padding-right: 32px;
}

.lp__eye {
  position: absolute;
  right: 0;
  top: 50%;
  transform: translateY(-50%);
  background: none;
  border: none;
  color: rgba(255, 255, 255, 0.5);
  cursor: pointer;
  padding: 4px;
  display: flex;
  align-items: center;
  justify-content: center;
  transition: color 0.2s;
}

.lp__eye:hover {
  color: rgba(255, 255, 255, 0.8);
}

/* --- LOGIN BUTTON --- */
.lp__btn-login {
  width: 100%;
  margin-top: 24px;
  padding: 12px 20px;
  border-radius: 50px;
  border: 1px solid rgba(160, 200, 255, 0.3);
  background: rgba(160, 200, 255, 0.28);
  color: #ffffff;
  font-size: 15px;
  font-weight: 500;
  cursor: pointer;
  transition:
    background 0.2s,
    transform 0.1s;
}

.lp__btn-login:hover:not(:disabled) {
  background: rgba(160, 200, 255, 0.42);
}

.lp__btn-login:active:not(:disabled) {
  transform: scale(0.98);
}

.lp__btn-login:disabled {
  opacity: 0.35;
  cursor: not-allowed;
}

.lp__spinner {
  display: inline-block;
  width: 18px;
  height: 18px;
  border: 2px solid rgba(255, 255, 255, 0.3);
  border-top-color: #ffffff;
  border-radius: 50%;
  animation: lp-spin 0.6s linear infinite;
}

@keyframes lp-spin {
  to {
    transform: rotate(360deg);
  }
}

/* --- SIGNUP --- */
.lp__signup {
  margin-top: 16px;
  font-size: 13px;
  text-align: center;
  color: rgba(255, 255, 255, 0.5);
}

.lp__signup-link {
  color: rgba(255, 255, 255, 0.7);
  text-decoration: none;
  transition: color 0.2s;
}

.lp__signup-link:hover {
  color: #ffffff;
}

.lp__loading {
  display: flex;
  align-items: center;
  justify-content: center;
  min-height: 120px;
}

/* --- LAYER 4: ROBOT --- */
.lp__robot {
  position: absolute !important;
  width: min(760px, 72vw) !important;
  height: auto !important;
  right: -16px !important;
  bottom: -84px !important;
  z-index: 4 !important;
  pointer-events: none !important;
  user-select: none !important;
  filter: drop-shadow(0 10px 30px rgba(0, 0, 0, 0.3));
}

/* --- DARK MODE OVERRIDES --- */
:root.dark .lp__btn-sso {
  background: rgba(255, 255, 255, 0.08);
  border-color: rgba(255, 255, 255, 0.15);
}

:root.dark .lp__field {
  border-bottom-color: rgba(255, 255, 255, 0.15);
  color: rgba(255, 255, 255, 0.9);
}

:root.dark .lp__field::placeholder {
  color: rgba(255, 255, 255, 0.25);
}

:root.dark .lp__label {
  color: rgba(255, 255, 255, 0.5);
}

:root.dark .lp__divider-line {
  border-top-color: rgba(255, 255, 255, 0.15);
}

:root.dark .lp__divider-dot {
  border-color: rgba(255, 255, 255, 0.25);
}

/* --- RESPONSIVE --- */
@media (max-width: 1023px) {
  .lp {
    align-items: flex-start;
    padding: 28px 20px;
  }

  .lp__wrapper {
    width: 95vw;
    min-height: 0;
    flex-direction: column;
    align-items: center !important;
    justify-content: flex-start !important;
    padding: 0;
  }

  .lp__auth-stack {
    margin-left: 0;
    width: min(400px, calc(100vw - 40px));
    padding-top: 128px;
  }

  .lp__card {
    padding: 68px 28px 32px !important;
  }

  .lp__robot {
    display: none;
  }
}

@media (max-width: 480px) {
  .lp {
    min-height: 100dvh;
    padding: 16px;
  }

  .lp__wrapper {
    width: 100%;
  }

  .lp__auth-stack {
    width: 100%;
  }

  .lp__card {
    border-radius: 18px !important;
    padding: 62px 22px 28px !important;
  }

  .lp__logo {
    top: 2px !important;
  }

  .lp__logo-img {
    width: min(220px, 74vw) !important;
  }

  .lp__pw-row {
    align-items: flex-start;
    gap: 8px;
  }

  .lp__forgot {
    max-width: 45%;
    text-align: right;
    line-height: 1.2;
  }
}
</style>
