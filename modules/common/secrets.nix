{
  sops.age = {
    keyFile = "/var/lib/sops-nix/key.txt";
    generateKey = false;
    sshKeyPaths = [ ];
  };
  sops.gnupg.sshKeyPaths = [ ];
  sops.defaultSopsFormat = "yaml";
}
