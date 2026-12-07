export class UserCreation extends UserCreationScreenElementBase {
  static get is() { return "user-creation-element"; }
  static get template() { return getTemplate(); }
  static get properties() {
    return {
      userName_: {type: String, value: ""}, password_: {type: String, value: ""}, confirm_: {type: String, value: ""},
      error_: {type: String, value: ""}, status_: {type: String, value: ""}, busy_: {type: Boolean, value: false}, show_: {type: Boolean, value: false},
      isBackButtonVisible_: {type: Boolean, value: false},
    };
  }
  get EXTERNAL_API() { return ["setIsBackButtonVisible", "setTriageStep", "setChildSetupStep", "setDefaultStep"]; }
  defaultUIStep() { return UserCreationUIState.CREATE; }
  get UI_STEPS() { return UserCreationUIState; }
  ready() { super.ready(); this.initializeLoginScreen("UserCreationScreen"); }
  getOobeUIInitialState() { return OobeUiState.GAIA_SIGNIN; }
  onBeforeShow() { super.onBeforeShow(); this.clear_(); this.error_ = foxbatProblem; foxbatProblem = ""; }
  onBeforeHide() { super.onBeforeHide(); this.clear_(); }
  clear_() { this.userName_ = ""; this.password_ = ""; this.confirm_ = ""; this.error_ = ""; this.status_ = ""; this.busy_ = false; this.show_ = false; }
  passwordType_(show) { return show ? "text" : "password"; }
  onShow_(e) { this.show_ = e.target.checked; }
  setIsBackButtonVisible(v) { this.isBackButtonVisible_ = v; }
  // Google enrollment and child accounts do not exist in Foxbat. (With GAIA_SIGNIN there's no button for enrollment.)
  setDefaultStep() { Oobe.getInstance().setOobeUiState(OobeUiState.GAIA_SIGNIN); this.setUIStep(UserCreationUIState.CREATE); }
  setTriageStep() { this.setDefaultStep(); }
  setChildSetupStep() { this.setDefaultStep(); }
  cancel() { if (this.isBackButtonVisible_) this.onBackClicked_(); }
  onBackClicked_() { if (!this.busy_) this.userActed(UserAction.CANCEL); }
  onKey_(e) { if (e.key === "Enter") this.onNextClicked_(); }
  onNextClicked_() {
    if (this.busy_) return;
    const name = this.userName_.trim().toLowerCase();
    if (!/^[a-z][a-z0-9_-]{0,31}$/.test(name)) {
      this.error_ = "Usernames start with a letter and use only letters, numbers, - and _."; return;
    }
    if (this.password_.length < 4) { this.error_ = "Use at least 4 characters for your password."; return; }
    if (this.password_ !== this.confirm_) { this.error_ = "The passwords don't match."; return; }
    this.error_ = ""; this.busy_ = true; this.status_ = "Creating your account…";
    // A random local id stands in for the Google account id.
    const id = "9" + Array.from(crypto.getRandomValues(new Uint8Array(20)), (b) => b % 10).join("");
    foxbatMaking = {name, since: Date.now()};
    // This page stays until the account is ready. (Chrome's own way of doing this shows Google's page meanwhile.)
    chrome.send("OobeTestApi.completeLogin", [id, name + "@foxbat.local", this.password_]);
    this.watch_();
  }
  watch_() {
    if (!foxbatMaking) return;
    const screen = Oobe.getInstance().currentScreen?.id, {name, since} = foxbatMaking, seconds = (Date.now() - since) / 1000;
    if (FOXBAT_GOOGLE.includes(screen)) {
      foxbatMaking = null;
      foxbatProblem = FOXBAT_TAKEN.includes(screen) ? `This computer already has an account called ${name}. Choose another name.` : "Foxbat couldn't create the account. Please try again.";
      chrome.send("OobeTestApi.advanceToScreen", ["user-creation"]);
      return;
    }
    if (screen !== "user-creation") { foxbatMaking = null; return; }
    if (seconds > 120) {
      foxbatMaking = null; this.busy_ = false; this.status_ = "";
      this.error_ = "Foxbat couldn't create the account. Restart the computer and try again."; return;
    }
    if (seconds > 8) this.status_ = "Still creating your account. Please don't turn the computer off.";
    setTimeout(() => this.watch_(), 200);
  }
}
// Where Chrome goes if it can't sign in with what was typed here. They're all about Google accounts.
const FOXBAT_TAKEN = ["cryptohome-recovery", "gaia-password-changed", "enter-old-password"];
const FOXBAT_GOOGLE = [...FOXBAT_TAKEN, "gaia-signin", "signin-fatal-error", "osauth-error", "local-password-setup", "online-authentication-screen", "recovery-eligibility"];
// The account being made, and what to say when this page is shown again.
let foxbatMaking = null, foxbatProblem = "";
customElements.define(UserCreation.is, UserCreation);
