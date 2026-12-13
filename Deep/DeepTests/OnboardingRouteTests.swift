import Testing
import Foundation
@testable import Deep

/// Which onboarding step a requested route really leads to: the paywall only
/// when the remote config turns it on, and no account step for someone who is
/// already signed in. Plus the wire contract the switch rides on.
struct OnboardingRouteTests {
  @Test("Sign-up skips the paywall unless the remote config turns it on")
  func paywallFollowsTheSwitch() {
    #expect(OnboardingRoute.premium.resolved(isSignedIn: true, showsPaywall: false) == .craftingSpace)
    #expect(OnboardingRoute.premium.resolved(isSignedIn: true, showsPaywall: true) == .premium)
  }

  @Test("A signed-in member skips account creation, whatever the switch says")
  func signedInSkipsCreateAccount() {
    #expect(OnboardingRoute.createAccount.resolved(isSignedIn: true, showsPaywall: true) == .craftingSpace)
    #expect(OnboardingRoute.createAccount.resolved(isSignedIn: true, showsPaywall: false) == .craftingSpace)
    #expect(OnboardingRoute.createAccount.resolved(isSignedIn: false, showsPaywall: false) == .createAccount)
  }

  @Test(
    "Every other step passes through untouched",
    arguments: [
      OnboardingRoute.quiz(index: 0), .quiz(index: 3), .mindTree, .signUp, .logIn, .craftingSpace,
      .forgotPassword(email: "a@deep.app"), .resetPassword(email: "a@deep.app"),
    ]
  )
  func otherRoutesPassThrough(route: OnboardingRoute) {
    for signedIn in [false, true] {
      for showsPaywall in [false, true] {
        #expect(route.resolved(isSignedIn: signedIn, showsPaywall: showsPaywall) == route)
      }
    }
  }

  @Test("Only log in and password reset sign a returning member in")
  func signInRoutes() {
    #expect(OnboardingRoute.logIn.signsIn)
    #expect(OnboardingRoute.resetPassword(email: "a@deep.app").signsIn)
    #expect(!OnboardingRoute.forgotPassword(email: "a@deep.app").signsIn)
    #expect(!OnboardingRoute.signUp.signsIn)
    #expect(!OnboardingRoute.quiz(index: 0).signsIn)
  }

  @Test("No config yet reads as no paywall")
  func emptyConfigHasNoPaywall() {
    #expect(OnboardingConfig.empty.showsPaywall == false)
    #expect(OnboardingConfig.fixture.showsPaywall == false)
  }

  @Test("A server older than the switch decodes as no paywall")
  func olderServerDecodes() throws {
    let json = Data(#"{"questions":[],"mindTrees":[]}"#.utf8)
    let dto = try JSONDecoder().decode(OnboardingConfigDTO.self, from: json)
    #expect(dto.showPaywall == nil)
  }

  @Test("The server's switch decodes either way")
  func currentServerDecodes() throws {
    for value in [false, true] {
      let json = Data(#"{"questions":[],"mindTrees":[],"showPaywall":\#(value)}"#.utf8)
      let dto = try JSONDecoder().decode(OnboardingConfigDTO.self, from: json)
      #expect(dto.showPaywall == value)
    }
  }

  @Test("No config yet hides Forgot password")
  func emptyConfigHidesForgotPassword() {
    #expect(OnboardingConfig.empty.showsForgotPassword == false)
    #expect(OnboardingConfig.fixture.showsForgotPassword == false)
  }

  @Test("A server older than the forgot-password switch decodes as hidden")
  func olderServerHidesForgotPassword() throws {
    let json = Data(#"{"questions":[],"mindTrees":[],"showPaywall":false}"#.utf8)
    let dto = try JSONDecoder().decode(OnboardingConfigDTO.self, from: json)
    #expect(dto.showForgotPassword == nil)
  }

  @Test("The forgot-password switch decodes either way")
  func forgotPasswordSwitchDecodes() throws {
    for value in [false, true] {
      let json = Data(#"{"questions":[],"mindTrees":[],"showForgotPassword":\#(value)}"#.utf8)
      let dto = try JSONDecoder().decode(OnboardingConfigDTO.self, from: json)
      #expect(dto.showForgotPassword == value)
    }
  }
}
