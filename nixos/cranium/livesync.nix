# CouchDB for Self-hosted LiveSync, the Obsidian plugin that syncs Evelyn's
# vault between nixpad and the phone: livesync.internal.qwt.ch, through nginx
# on packardserver (https, which Obsidian on the phone insists on) and only
# in the overlay.
#
# The plugin creates its database itself and logs in as the admin
# `obsidian`. It encrypts the notes before they leave the device, with a
# passphrase that is not on any server. Losing it loses this copy, not the
# vault on the devices.
#
# The password is livesync/couchdb_password in secrets.yaml. CouchDB hashes
# it on the first start and keeps the hash in /var/lib/couchdb/local.ini,
# which wins from then on. To change it: change the secret, delete the
# `obsidian =` line in local.ini, restart couchdb.
# local.ini also holds the server's uuid, by which the devices remember how
# far they have synced, so it has to survive a reboot.
#
# The nightly backup copies the files while CouchDB runs. Its manual allows
# that: it only ever appends to them.
{ config, ... }:
let
  port = 5984;
in {
  services.couchdb = {
    enable = true;
    bindAddress = "0.0.0.0";
    inherit port;
    extraConfigFiles = [ config.sops.templates."couchdb-admin.ini".path ];
    # What LiveSync's own setup script sets (utils/couchdb/provision.ts
    # there). Some of it twice: the plugin reads CouchDB's version from the
    # Server header, which nginx replaces, and then checks the names from
    # before CouchDB 3.2.
    extraConfig = {
      couchdb = {
        single_node = true;
        max_document_size = 50000000;
      };
      cluster.n = 1;
      chttpd = {
        require_valid_user = true;
        enable_cors = true;
        max_http_request_size = 4294967296;
      };
      chttpd_auth.require_valid_user = true;
      httpd = {
        WWW-Authenticate = ''Basic realm="couchdb"'';
        enable_cors = true;
      };
      # Obsidian on the desktop, on iOS and on Android
      cors = {
        credentials = true;
        origins = "app://obsidian.md,capacitor://localhost,http://localhost";
      };
      # otherwise a line in the journal for every request
      log.level = "warning";
    };
  };

  systemd.services.couchdb.serviceConfig.Restart = "on-failure";

  sops.secrets."livesync/couchdb_password" = { };
  sops.templates."couchdb-admin.ini" = {
    owner = "couchdb";
    restartUnits = [ "couchdb.service" ];
    content = ''
      [admins]
      obsidian = ${config.sops.placeholder."livesync/couchdb_password"}
    '';
  };

  environment.persistence."/persist".directories = [{
    directory = "/var/lib/couchdb";
    user = "couchdb";
    group = "couchdb";
    mode = "0700";
  }];

  overlay.accept.packardserver = [ port ];
}
