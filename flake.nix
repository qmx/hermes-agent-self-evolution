{
  description = "Hermes Agent Self-Evolution";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);

      mkHermes = pkgs:
        let
          lib = pkgs.lib;

          python = pkgs.python313.override {
            packageOverrides = final: prev: {
              gepa = final.buildPythonPackage rec {
                pname = "gepa";
                version = "0.0.26";
                format = "wheel";

                src = pkgs.fetchurl {
                  url = "https://files.pythonhosted.org/packages/py3/g/gepa/${pname}-${version}-py3-none-any.whl";
                  hash = "sha256-Mx5A2Gk6QZLeLrOytN8Q1BDq1JFz90jVDDKgNc90bmM=";
                };

                dependencies = with final; [
                  litellm
                  pydantic
                  pyyaml
                ];

                doCheck = false;
                pythonImportsCheck = [ "gepa" ];

                meta = {
                  description = "Genetic-Pareto Prompt Evolution library";
                  homepage = "https://github.com/gepa-ai/gepa";
                  license = lib.licenses.mit;
                };
              };

              dspy = final.buildPythonPackage rec {
                pname = "dspy";
                version = "3.1.3";
                format = "wheel";

                src = pkgs.fetchurl {
                  url = "https://files.pythonhosted.org/packages/py3/d/dspy/${pname}-${version}-py3-none-any.whl";
                  hash = "sha256-JvmDNy67KEMkzCFiRY97zlCe9e97SL5Mn0kPoG6nPjc=";
                };

                dependencies = [
                  final.anyio
                  final.asyncer
                  final.cachetools
                  final.cloudpickle
                  final.diskcache
                  final.gepa
                  final."json-repair"
                  final.litellm
                  final.mcp
                  final.numpy
                  final.openai
                  final.optuna
                  final.orjson
                  final.pydantic
                  final.regex
                  final.requests
                  final.tenacity
                  final.tqdm
                  final.xxhash
                ];

                pythonRelaxDeps = [ "asyncer" ];
                doCheck = false;
                pythonImportsCheck = [ "dspy" ];

                meta = {
                  description = "Programming framework for language models";
                  homepage = "https://dspy.ai/";
                  license = lib.licenses.mit;
                };
              };
            };
          };

          pythonEnv = python.withPackages (ps: [
            ps.click
            ps.dspy
            ps.openai
            ps.pyyaml
            ps.pytest
            ps."pytest-asyncio"
            ps.reportlab
            ps.rich
          ]);

          package = python.pkgs.buildPythonApplication rec {
            pname = "hermes-agent-self-evolution";
            version = "0.1.0";
            format = "other";

            src = ./.;

            dontBuild = true;
            nativeBuildInputs = [ pkgs.makeWrapper ];
            doCheck = false;
            doInstallCheck = true;

            postPatch = ''
              substituteInPlace evolution/core/external_importers.py \
                --replace-fail 'Path(__file__).parent.parent.parent / "datasets" / "skills" / skill_name' 'Path("datasets") / "skills" / skill_name'
            '';

            installPhase = let
              pythonPath = "$out/share/${pname}";
            in ''
              runHook preInstall

              mkdir -p $out/bin ${pythonPath}

              cp -r evolution ${pythonPath}/
              cp generate_report.py ${pythonPath}/
              cp README.md ${pythonPath}/
              if [ -f PLAN.md ]; then
                cp PLAN.md ${pythonPath}/
              fi

              makeWrapper ${pythonEnv}/bin/python $out/bin/hermes-agent-self-evolution \
                --set PYTHONPATH ${pythonPath} \
                --prefix PATH : ${lib.makeBinPath [ pythonEnv ]} \
                --add-flags "-m evolution.skills.evolve_skill"

              makeWrapper ${pythonEnv}/bin/python $out/bin/hermes-agent-self-evolution-import \
                --set PYTHONPATH ${pythonPath} \
                --prefix PATH : ${lib.makeBinPath [ pythonEnv ]} \
                --add-flags "-m evolution.core.external_importers"

              makeWrapper ${pythonEnv}/bin/python $out/bin/hermes-agent-self-evolution-report \
                --set PYTHONPATH ${pythonPath} \
                --prefix PATH : ${lib.makeBinPath [ pythonEnv ]} \
                --add-flags "${pythonPath}/generate_report.py"

              runHook postInstall
            '';

            installCheckPhase = ''
              $out/bin/hermes-agent-self-evolution --help > /dev/null
              $out/bin/hermes-agent-self-evolution-import --help > /dev/null
              ${pythonEnv}/bin/python -c 'import dspy, gepa'
            '';

            meta = with lib; {
              description = "Evolutionary self-improvement for Hermes Agent — optimize skills, prompts, tool descriptions, and code using DSPy + GEPA";
              homepage = "https://github.com/NousResearch/hermes-agent-self-evolution";
              license = licenses.mit;
              mainProgram = "hermes-agent-self-evolution";
              platforms = platforms.unix;
            };
          };
        in {
          inherit package pythonEnv;
        };
    in {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          hermes = mkHermes pkgs;
        in {
          hermes-agent-self-evolution = hermes.package;
          default = hermes.package;
        });

      apps = forAllSystems (system:
        let
          pkg = self.packages.${system}.default;
        in {
          default = {
            type = "app";
            program = "${pkg}/bin/hermes-agent-self-evolution";
          };

          importer = {
            type = "app";
            program = "${pkg}/bin/hermes-agent-self-evolution-import";
          };

          report = {
            type = "app";
            program = "${pkg}/bin/hermes-agent-self-evolution-report";
          };
        });

      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          hermes = mkHermes pkgs;
        in {
          default = pkgs.mkShell {
            packages = [
              hermes.pythonEnv
              pkgs.nixfmt
            ];
          };
        });

      formatter = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
        in pkgs.nixfmt);
    };
}
