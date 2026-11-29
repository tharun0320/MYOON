import { Link, Navigate, useSearchParams } from 'react-router';
import { BrandMark } from '../../../app/layout/Brand';
import { FixtureBanner } from '../../../app/layout/FixtureBanner';
import { useRepositories } from '../../../app/repositories';
import { Icon } from '../../../shared/ui/Icon';
import { LoadingState } from '../../../shared/ui/States';
import { sanitizeReturnTo, useSessionQuery, useStartFixtureSession } from '../session-queries';
import { RegisterIcon, type RegisterIconName } from './RegisterIcons';
import { SignInDevPanel } from './SignInDevPanel';
import { SignInOtpForm } from './SignInOtpForm';
import '../../../shared/styles/register.css';
import '../../../shared/styles/signin.css';

const FEATURES: readonly { icon: RegisterIconName; label: string }[] = [
  { icon: 'clipboardCheck', label: 'Order management' },
  { icon: 'package', label: 'Inventory control' },
  { icon: 'storePerformance', label: 'Store performance' },
];

/**
 * `/sign-in` — Returning seller sign-in companion to `/register`.
 *
 * Uses the approved onboarding visual language (Icy Glaze canvas, MYOON | Seller
 * header, hero with three feature cards, and white authentication card). Registered
 * mobile number + OTP is the approved returning-seller sign-in design, while live OTP
 * delivery remains disconnected until backend integration; the form stays honestly disabled
 * and fixture personas live in a separate collapsed disclosure panel (`Open fixture preview`)
 * compiled out of release builds.
 */
export function SignInPage() {
  const [searchParams] = useSearchParams();
  const returnTo = sanitizeReturnTo(searchParams.get('returnTo'));
  const sessionQuery = useSessionQuery();
  const { fixtureControls, signIn } = useRepositories();
  const startFixture = useStartFixtureSession(returnTo);

  if (sessionQuery.data != null) return <Navigate to={returnTo ?? '/'} replace />;

  const isFixtureMode = (!import.meta.env.PROD || import.meta.env.MODE === 'fixtures') && fixtureControls !== null;

  return (
    <div className="reg signin-page">
      <FixtureBanner />

      <header className="reg-header">
        <BrandMark />
        <p className="reg-header__signin">
          <span className="reg-header__lead">New to MYOON?</span>{' '}
          <Link className="reg-link reg-link--strong" to="/register">
            Create an account
          </Link>
        </p>
      </header>

      <main id="main" className="reg__main" tabIndex={-1}>
        <div className="reg-hero">
          <p className="reg-hero__title">
            Welcome back <br />
            to <span className="reg-hero__brand">MYOON</span>
          </p>
          <p className="reg-hero__lede">Manage your store, track orders and grow your business—all in one place.</p>
          <ul className="reg-features">
            {FEATURES.map((feature) => (
              <li key={feature.icon} className="reg-feature">
                <RegisterIcon name={feature.icon} size={32} />
                <span>{feature.label}</span>
              </li>
            ))}
          </ul>
        </div>

        <div className="reg__aside">
          <section className="reg__card signin-card" aria-labelledby="signin-title">
            <div className="reg__card-icon" aria-hidden="true">
              <RegisterIcon name="storefront" size={30} />
            </div>
            <h1 className="reg__title" id="signin-title">
              Sign in to your store
            </h1>
            <p className="signin-card__welcome">Welcome back, seller.</p>

            {sessionQuery.isError ? (
              <div className="reg-alert signin-card__error" role="alert">
                <Icon name="alert" size={18} />
                <div>
                  <p>Could not verify your session status. Check your connection and try again.</p>
                  <button
                    type="button"
                    className="reg-link reg-link--strong signin-card__retry"
                    onClick={() => {
                      void sessionQuery.refetch();
                    }}
                  >
                    Try again
                  </button>
                </div>
              </div>
            ) : null}

            {signIn !== null ? (
              sessionQuery.isPending ? (
                <LoadingState label="Checking your session" lines={2} />
              ) : (
                <SignInOtpForm signIn={signIn} returnTo={returnTo} />
              )
            ) : (
              <>
                <div className="signin-notice" role="note">
                  <Icon name="info" size={18} />
                  <p>Sign-in is unavailable in this preview. No verification code will be sent.</p>
                </div>

                {sessionQuery.isPending ? <LoadingState label="Checking your session" lines={2} /> : null}

                <form
                  className="reg-form signin-form"
                  aria-describedby="signin-disabled-note"
                  onSubmit={(event) => {
                    event.preventDefault();
                  }}
                >
                  <fieldset disabled className="signin-fieldset">
                    <legend className="visually-hidden">Account sign-in (not connected)</legend>
                    <div className="reg-field">
                      <label className="reg-field__label" htmlFor="signin-mobile">
                        Mobile number
                      </label>
                      <div className="reg-control signin-control--disabled">
                        <span className="reg-control__prefix" aria-hidden="true">
                          +91
                        </span>
                        <input
                          id="signin-mobile"
                          name="mobile"
                          className="reg-control__input"
                          type="tel"
                          inputMode="numeric"
                          pattern="[0-9 ]*"
                          autoComplete="tel-national"
                          placeholder="Enter your mobile number"
                          maxLength={11}
                        />
                      </div>
                    </div>
                    <button type="submit" className="reg-btn">
                      <span>Send code</span>
                      <RegisterIcon name="arrowRight" size={18} />
                    </button>
                  </fieldset>
                </form>

                <div className="reg__note signin-card__footer">
                  <p id="signin-disabled-note">Use the mobile number registered with MYOON.</p>
                  {!isFixtureMode ? <p className="signin-card__unconnected">This build has no seller backend connected.</p> : null}
                </div>
              </>
            )}
          </section>
        </div>
      </main>

      {isFixtureMode ? (
        <SignInDevPanel
          personas={fixtureControls.personas}
          isPending={startFixture.isPending}
          isError={startFixture.isError}
          error={startFixture.error}
          onSelectPersona={(personaId) => {
            startFixture.mutate(personaId);
          }}
        />
      ) : null}
    </div>
  );
}
