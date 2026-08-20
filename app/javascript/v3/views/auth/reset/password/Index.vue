<script>
import { useVuelidate } from '@vuelidate/core';
import { useAlert } from 'dashboard/composables';
import { required, minLength, email } from '@vuelidate/validators';
import { useBranding } from 'shared/composables/useBranding';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { resetPassword } from '../../../../api/auth';

import resetBgImage from 'assets/images/auth/auth--bg-gradient.png';
import resetLogoImage from 'assets/images/auth/auth--logo.png';
import resetRobotImage from 'assets/images/auth/auth--robot.png';

export default {
  components: { Icon },
  setup() {
    const { replaceInstallationName } = useBranding();
    return { v$: useVuelidate(), replaceInstallationName };
  },
  data() {
    return {
      resetBgImage,
      resetLogoImage,
      resetRobotImage,
      credentials: { email: '' },
      resetPassword: {
        message: '',
        showLoading: false,
      },
      error: '',
    };
  },
  validations() {
    return {
      credentials: {
        email: {
          required,
          email,
          minLength: minLength(4),
        },
      },
    };
  },
  methods: {
    showAlertMessage(message) {
      this.resetPassword.showLoading = false;
      useAlert(message);
    },
    submit() {
      this.v$.credentials.email.$touch();
      if (this.v$.credentials.email.$invalid) return;

      this.resetPassword.showLoading = true;
      resetPassword(this.credentials)
        .then(res => {
          let successMessage = this.$t('RESET_PASSWORD.API.SUCCESS_MESSAGE');
          if (res.data && res.data.message) {
            successMessage = res.data.message;
          }
          this.showAlertMessage(successMessage);
        })
        .catch(error => {
          let errorMessage = this.$t('RESET_PASSWORD.API.ERROR_MESSAGE');
          if (error?.response?.data?.message) {
            errorMessage = error.response.data.message;
          }
          this.showAlertMessage(errorMessage);
        });
    },
  },
};
</script>

<template>
  <main class="rp">
    <img :src="resetBgImage" alt="" class="rp__bg" />

    <div class="rp__wrapper">
      <div class="rp__auth-stack">
        <div class="rp__logo">
          <img
            :src="resetLogoImage"
            alt="1980 TIC-CLOUD"
            class="rp__logo-img"
          />
        </div>

        <section class="rp__card">
          <div class="rp__heading-icon" aria-hidden="true">
            <Icon icon="i-lucide-mail-key" class="size-5" />
          </div>
          <h1 class="rp__title">
            {{ $t('RESET_PASSWORD.TITLE') }}
          </h1>
          <p class="rp__description">
            {{ replaceInstallationName($t('RESET_PASSWORD.DESCRIPTION')) }}
          </p>

          <form class="rp__form" @submit.prevent="submit">
            <div class="rp__input-group">
              <label for="reset-email" class="rp__label">
                {{ $t('LOGIN.EMAIL.LABEL') }}
              </label>
              <input
                id="reset-email"
                v-model="credentials.email"
                type="email"
                name="email_address"
                class="rp__field"
                :class="{ 'rp__field--error': v$.credentials.email.$error }"
                :placeholder="$t('RESET_PASSWORD.EMAIL.PLACEHOLDER')"
                data-testid="email_input"
                autocomplete="email"
                required
                @blur="v$.credentials.email.$touch"
              />
              <p
                v-if="v$.credentials.email.$error"
                class="rp__error"
                role="alert"
              >
                {{ $t('RESET_PASSWORD.EMAIL.ERROR') }}
              </p>
            </div>

            <button
              type="submit"
              class="rp__submit"
              data-testid="submit_button"
              :disabled="
                v$.credentials.email.$invalid || resetPassword.showLoading
              "
            >
              <span v-if="resetPassword.showLoading" class="rp__spinner" />
              <span v-else>{{ $t('RESET_PASSWORD.SUBMIT') }}</span>
            </button>
          </form>

          <router-link to="/auth/login" class="rp__back">
            <Icon icon="i-lucide-arrow-left" class="size-4" />
            <span>
              {{ $t('RESET_PASSWORD.GO_BACK_TO_LOGIN') }}
              {{ $t('COMMON.CLICK_HERE') }}
            </span>
          </router-link>
        </section>
      </div>

      <img :src="resetRobotImage" alt="" class="rp__robot" />
    </div>
  </main>
</template>

<style lang="scss" scoped>
.rp {
  position: relative;
  display: flex;
  align-items: center;
  justify-content: center;
  width: 100%;
  min-height: 100vh;
  padding: clamp(24px, 6vh, 64px) 20px;
  overflow-x: clip;
}

.rp__bg {
  position: absolute;
  z-index: 0;
  inset: 0;
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: center;
}

.rp__wrapper {
  position: relative;
  z-index: 1;
  display: flex;
  align-items: center;
  justify-content: flex-start;
  width: 100%;
  max-width: 1040px;
  min-height: min(640px, calc(100vh - 48px));
}

.rp__auth-stack {
  position: relative;
  z-index: 6;
  display: flex;
  flex-direction: column;
  align-items: center;
  width: min(360px, calc(100vw - 40px));
  margin-left: clamp(16px, 8vw, 88px);
  padding-top: 128px;
}

.rp__logo {
  position: absolute;
  z-index: 1;
  top: 6px;
  left: 50%;
  padding: 0;
  transform: translateX(-50%);
}

.rp__logo-img {
  display: block;
  width: min(242px, 70vw);
  height: auto;
  border-radius: 14px;
  box-shadow: 0 10px 22px rgba(0, 0, 0, 0.22);
}

.rp__card {
  position: relative;
  z-index: 3;
  width: 100%;
  padding: 64px 30px 32px;
  border: 1px solid rgba(255, 255, 255, 0.14);
  border-radius: 28px;
  background: rgba(255, 255, 255, 0.07);
  box-shadow: 0 8px 40px rgba(0, 0, 0, 0.35);
  color: #ffffff;
  backdrop-filter: blur(20px);
  -webkit-backdrop-filter: blur(20px);
}

.rp__heading-icon {
  display: grid;
  place-items: center;
  width: 42px;
  height: 42px;
  margin-bottom: 18px;
  border: 1px solid rgba(110, 231, 255, 0.32);
  border-radius: 12px;
  background: rgba(34, 211, 238, 0.1);
  color: #8beaff;
}

.rp__title {
  margin: 0;
  color: #ffffff;
  font-size: 1.55rem;
  font-weight: 650;
  line-height: 1.2;
}

.rp__description {
  margin: 10px 0 0;
  color: rgba(238, 248, 255, 0.68);
  font-size: 0.875rem;
  line-height: 1.55;
}

.rp__form {
  display: flex;
  flex-direction: column;
  gap: 20px;
  margin-top: 28px;
}

.rp__input-group {
  display: flex;
  flex-direction: column;
  gap: 7px;
}

.rp__label {
  color: rgba(255, 255, 255, 0.62);
  font-size: 0.75rem;
}

.rp__field {
  width: 100%;
  padding: 9px 4px;
  border: 0;
  border-bottom: 1px solid rgba(255, 255, 255, 0.28);
  border-radius: 0;
  outline: 0;
  background: transparent;
  box-shadow: none;
  color: #ffffff;
  font-size: 0.875rem;
  appearance: none;
  transition: border-color 0.2s;
}

.rp__field::placeholder {
  color: rgba(255, 255, 255, 0.32);
}

.rp__field:focus {
  border-bottom-color: rgba(100, 210, 255, 0.9);
}

.rp__field--error {
  border-bottom-color: #fb7185;
}

.rp__error {
  margin: 0;
  color: #fda4af;
  font-size: 0.75rem;
}

.rp__submit {
  width: 100%;
  min-height: 44px;
  margin-top: 4px;
  padding: 11px 20px;
  border: 1px solid rgba(160, 200, 255, 0.3);
  border-radius: 50px;
  background: rgba(160, 200, 255, 0.28);
  color: #ffffff;
  font-size: 0.94rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background 0.2s,
    transform 0.1s;
}

.rp__submit:hover:not(:disabled) {
  background: rgba(160, 200, 255, 0.42);
}

.rp__submit:active:not(:disabled) {
  transform: scale(0.98);
}

.rp__submit:disabled {
  cursor: not-allowed;
  opacity: 0.38;
}

.rp__spinner {
  display: inline-block;
  width: 18px;
  height: 18px;
  border: 2px solid rgba(255, 255, 255, 0.3);
  border-top-color: #ffffff;
  border-radius: 50%;
  animation: rp-spin 0.6s linear infinite;
}

.rp__back {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  margin-top: 22px;
  color: rgba(255, 255, 255, 0.66);
  font-size: 0.8rem;
  line-height: 1.4;
  text-decoration: none;
  transition: color 0.2s;
}

.rp__back:hover {
  color: #ffffff;
}

.rp__robot {
  position: absolute;
  z-index: 4;
  right: -16px;
  bottom: -84px;
  width: min(760px, 72vw);
  height: auto;
  pointer-events: none;
  user-select: none;
  filter: drop-shadow(0 10px 30px rgba(0, 0, 0, 0.3));
}

@keyframes rp-spin {
  to {
    transform: rotate(360deg);
  }
}

@media (max-width: 1023px) {
  .rp {
    align-items: flex-start;
    padding: 28px 20px;
  }

  .rp__wrapper {
    justify-content: center;
    min-height: 0;
  }

  .rp__auth-stack {
    width: min(400px, calc(100vw - 40px));
    margin-left: 0;
  }

  .rp__robot {
    display: none;
  }
}

@media (max-width: 480px) {
  .rp {
    min-height: 100dvh;
    padding: 16px;
  }

  .rp__auth-stack {
    width: 100%;
  }

  .rp__card {
    padding: 60px 22px 28px;
    border-radius: 18px;
  }

  .rp__logo {
    top: 2px;
  }

  .rp__logo-img {
    width: min(220px, 74vw);
  }
}
</style>
