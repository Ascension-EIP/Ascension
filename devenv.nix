{
  pkgs,
  config,
  ...
}:

{
  dotenv.disableHint = true;

  # https://devenv.sh/basics/
  # env.GREET = "devenv";

  # https://devenv.sh/packages/
  packages = [ ];

  # https://devenv.sh/languages/
  languages = {
    go = {
      enable = true;
      version = "1.27.1";
    };
    javascript = {
      enable = true;
      npm.enable = true;
    };
    python = {
      enable = true;
      version = "3.11";
      uv = {
        enable = true;
        sync.enable = true;
      };
    };
  };

  # https://devenv.sh/processes/
  processes = {
    server = {
      exec = ''
        secretspec run -- go run ./cmd/server/main.go
      '';
      cwd = "${config.git.root}/apps/server";
      after = [
        "devenv:processes:postgres"
        "devenv:processes:rabbitmq"
        "devenv:processes:rustfs"
      ];
      restart = {
        on = "on_failure";
        max = 5;
      };
      ready = {
        http.get = {
          port = 8080;
          path = "/healthz";
          # host = "127.0.0.1"; # default
          # scheme = "http"; # default
        };
      };
      watch = {
        paths = [
          ./.
        ];
        extensions = [
          "go"
          "sum"
          "mod"
        ];
      };
    };
    cron = {
      exec = ''
        secretspec run -- go run ./cmd/cron/main.go
      '';
      cwd = "${config.git.root}/apps/server";
      after = [
        "devenv:processes:postgres"
        "devenv:processes:rustfs"
      ];
      restart = {
        on = "on_failure";
        max = 5;
      };
      watch = {
        paths = [
          ./.
        ];
        extensions = [
          "go"
          "sum"
          "mod"
        ];
      };
    };
    ai = {
      exec = ''
        secretspec run -- uv run worker
      '';
      cwd = "${config.git.root}/apps/ai";
      after = [
        "ai:sync"
        "devenv:processes:postgres"
        "devenv:processes:rabbitmq"
        "devenv:processes:rustfs"
      ];
      restart = {
        on = "on_failure";
        max = 5;
      };
      watch = {
        paths = [
          "${config.git.root}/apps/worker"
        ];
        extensions = [
          "py"
          "toml"
          "lock"
        ];
      };
    };
  };

  # https://devenv.sh/services/
  services = {
    postgres = {
      enable = true;
      package = pkgs.postgresql_18;
      initialDatabases = [
        {
          name = "ascension";
          user = "ascension";
          pass = "ascension";
        }
      ];
      listen_addresses = "localhost";
    };

    rustfs = {
      enable = true;
      consoleEnable = true;
      accessKey = "ascension";
      secretKey = "ascension";
    };

    rabbitmq = {
      enable = true;
      managementPlugin.enable = true;
      configItems = {
        default_user = "ascension";
        default_pass = "ascension";
      };
    };
  };

  # https://devenv.sh/scripts/
  scripts.schemas-generate.exec = ''
    out="$DEVENV_ROOT/internal/shared/models.go"
    npx --yes quicktype --src-lang schema $DEVENV_ROOT/../../schemas/*.schema.json \
            -o "$out" --lang go --just-types-and-package --package shared
    sed -i '/^import /d' "$out"
    goimports -w "$out"
  '';

  scripts.setup.exec = "go install -tags postgres github.com/golang-migrate/migrate/v4/cmd/migrate@v4.19.1";

  scripts.install.exec = "go mod download";

  scripts.format.exec = "go fmt ./...";

  scripts.lint.exec = "go vet ./...";

  scripts.build.exec = "secretspec run -- go build -o bin/server ./cmd/server";

  scripts.test.exec = "secretspec run -- go test ./...";

  scripts.update.exec = ''
    go get -u ./...
    go mod tidy
  '';

  scripts.migrate-db.exec = ''
    migrate -path ${config.git.root}/apps/server/migrations \
      -database "postgres://${config.secretspec.secrets.POSTGRES_USER}:${config.secretspec.secrets.POSTGRES_PASSWORD}@${
        config.secretspec.secrets.POSTGRES_HOST or "localhost"
      }:${
        config.secretspec.secrets.POSTGRES_PORT or "5432"
      }/${config.secretspec.secrets.POSTGRES_DB}?sslmode=disable" \
      up
  '';

  # https://devenv.sh/basics/
  enterShell = ''
    echo server devenv loaded !
  '';

  # https://devenv.sh/tasks/
  tasks = {
    "ai:download-model" = {
      exec = "bash scripts/download-depth-model.sh";
      cwd = "${config.git.root}/apps/ai";
      status = "test -f ${config.git.root}/apps/ai/models/depth_model.onnx";
    };

    "ai:sync" = {
      exec = "uv sync --frozen";
      cwd = "${config.git.root}/apps/ai";
      after = [ "ai:download-model" ];
    };
  };

  # https://devenv.sh/tests/
  # enterTest = ''
  #   echo "Running tests"
  #   git --version | grep --color=auto "${pkgs.git.version}"
  # '';

  # https://devenv.sh/git-hooks/
  # git-hooks.hooks.shellcheck.enable = true;

  # See full reference at https://devenv.sh/reference/options/
}
