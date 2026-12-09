{ pkgs }:
let
  release = pkgs.fetchurl {
    url = "https://github.com/IbcAlpha/IBC/releases/download/3.24.2/IBCLinux-3.24.2.zip";
    sha256 = "cc097ca1dfa75413a5fbe02e4743050af15f3308eb6a97c769b3cff9850c80c5";
  };
  handler = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/IbcAlpha/IBC/2be2ecd05d7707f97479fda9ad098fdcc15ab807/src/ibcalpha/ibc/SecondFactorAuthenticationDialogHandler.java";
    sha256 = "d1504d14e91d022833ade72756512f92a452f427e4ca8bb18485c379b7f7408e";
  };
in
pkgs.runCommand "ibc-3.24.2-with-totp" {
  nativeBuildInputs = [ pkgs.jdk17_headless pkgs.unzip ];
} ''
  unzip -p ${release} IBC.jar > IBC.jar
  echo 'ba4a359e7c55ad000074fb71a10323eb0886764fef45b1fe4d164a47b2a78365  IBC.jar' | sha256sum -c -
  cp ${handler} SecondFactorAuthenticationDialogHandler.java
  chmod u+w SecondFactorAuthenticationDialogHandler.java
  substituteInPlace SecondFactorAuthenticationDialogHandler.java \
    --replace-fail 'setLoginState(LoginManager.LoginState.TWO_FA_IN_PROGRESS);' \
      $'setLoginState(LoginManager.LoginState.TWO_FA_IN_PROGRESS);\n                TotpLogin.handle(window);'
  mkdir classes tests "$out"
  javac --release 11 -cp IBC.jar -d classes SecondFactorAuthenticationDialogHandler.java ${./TotpLogin.java}
  javac --release 11 -cp IBC.jar:classes -d tests ${./TotpLoginTest.java}
  java -cp IBC.jar:classes:tests ibcalpha.ibc.TotpLoginTest
  jar uf IBC.jar -C classes .
  install -m644 IBC.jar "$out/IBC.jar"
''
