BEGIN TRANSACTION;
CREATE TABLE artifact_changes (
    run_id        INTEGER NOT NULL REFERENCES runs(id) ON DELETE CASCADE,
    path          TEXT NOT NULL REFERENCES artifacts(path),
    change        TEXT NOT NULL CHECK (change IN ('added','modified','deleted','renamed')),
    old_path      TEXT,
    lines_added   INTEGER,
    lines_removed INTEGER,
    PRIMARY KEY (run_id, path)
);
INSERT INTO "artifact_changes" VALUES(1,'CLAUDE.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'README.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'tools/impl_index.py','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'tools/sync_backlog.py','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/01-game-design.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/02-tech-stack.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/03-architecture.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/04-aircraft-units.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/05-campaign-missions.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/06-controls-ux.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/07-performance-budgets.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/08-build-release.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/09-testing-qa.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/10-roadmap.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M0-foundation.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M1-flight.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M2-combat.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M3-missions.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M4-roles-ground.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M5-campaign.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M6-mobile-perf.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M7-content.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/backlog/M8-release.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/development/README.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'docs/development/implementation_index.sqlite3-journal','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(1,'.github/pull_request_template.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'assets/README.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'source_assets/README.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/11-art-bible.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/12-vfx-animation-video.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/13-audio.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/14-ui.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/15-mission-maps.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/16-asset-catalog.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(2,'docs/assets/README.md','added',NULL,NULL,NULL);
INSERT INTO "artifact_changes" VALUES(3,'.gitattributes','added',NULL,33,0);
INSERT INTO "artifact_changes" VALUES(3,'.gitignore','added',NULL,22,0);
INSERT INTO "artifact_changes" VALUES(3,'ASSETS_LICENSES.md','added',NULL,12,0);
INSERT INTO "artifact_changes" VALUES(3,'CHANGELOG.md','added',NULL,12,0);
INSERT INTO "artifact_changes" VALUES(3,'README.md','modified',NULL,2,0);
INSERT INTO "artifact_changes" VALUES(3,'assets/ui/icons/ui_neu_placeholder.png','added',NULL,3,0);
INSERT INTO "artifact_changes" VALUES(3,'tools/make_placeholder_png.py','added',NULL,50,0);
INSERT INTO "artifact_changes" VALUES(4,'assets/ui/icons/ui_neu_placeholder.png.import','added',NULL,43,0);
INSERT INTO "artifact_changes" VALUES(4,'content/aircraft/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'content/campaign/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'content/missions/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'content/units/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'content/weapons/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'docs/02-tech-stack.md','modified',NULL,1,1);
INSERT INTO "artifact_changes" VALUES(4,'icon.svg','added',NULL,7,0);
INSERT INTO "artifact_changes" VALUES(4,'icon.svg.import','added',NULL,46,0);
INSERT INTO "artifact_changes" VALUES(4,'packaging/flatpak/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'packaging/linux/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'project.godot','added',NULL,45,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ai/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/campaign/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/combat/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/core/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/data/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/flight/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/input/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/mission/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ui/boot/boot.gd','added',NULL,17,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ui/boot/boot.gd.uid','added',NULL,1,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ui/boot/boot.tscn','added',NULL,6,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ui/main_menu/main_menu.gd','added',NULL,10,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ui/main_menu/main_menu.gd.uid','added',NULL,1,0);
INSERT INTO "artifact_changes" VALUES(4,'src/ui/main_menu/main_menu.tscn','added',NULL,40,0);
INSERT INTO "artifact_changes" VALUES(4,'tests/integration/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'tests/mission_smoke/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(4,'tests/unit/.gitkeep','added',NULL,0,0);
INSERT INTO "artifact_changes" VALUES(5,'gdlintrc','added',NULL,53,0);
INSERT INTO "artifact_changes" VALUES(5,'requirements-dev.txt','added',NULL,3,0);
INSERT INTO "artifact_changes" VALUES(5,'tools/lint.sh','added',NULL,22,0);
CREATE TABLE artifact_dependencies (
    from_path TEXT NOT NULL REFERENCES artifacts(path),
    to_path   TEXT NOT NULL,                       -- may point to a not-yet-indexed path
    kind      TEXT NOT NULL CHECK (kind IN
              ('extends','preload','load','class_ref','ext_resource','autoload','python_import','doc_link')),
    PRIMARY KEY (from_path, to_path, kind)
);
INSERT INTO "artifact_dependencies" VALUES('README.md','CLAUDE.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/01-game-design.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/02-tech-stack.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/03-architecture.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/04-aircraft-units.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/05-campaign-missions.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/06-controls-ux.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/07-performance-budgets.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/08-build-release.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/09-testing-qa.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/10-roadmap.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/assets/README.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('README.md','docs/development/README.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('src/ui/boot/boot.tscn','src/ui/boot/boot.gd','ext_resource');
INSERT INTO "artifact_dependencies" VALUES('src/ui/main_menu/main_menu.tscn','src/ui/main_menu/main_menu.gd','ext_resource');
INSERT INTO "artifact_dependencies" VALUES('assets/README.md','docs/assets/16-asset-catalog.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('assets/README.md','docs/assets/README.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('tools/impl_index.py','tools/sync_backlog.py','python_import');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M0-foundation.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M1-flight.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M2-combat.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M3-missions.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M4-roles-ground.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M5-campaign.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M6-mobile-perf.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M7-content.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/10-roadmap.md','docs/backlog/M8-release.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/11-art-bible.md','docs/assets/15-mission-maps.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/README.md','docs/assets/11-art-bible.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/README.md','docs/assets/12-vfx-animation-video.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/README.md','docs/assets/13-audio.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/README.md','docs/assets/14-ui.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/README.md','docs/assets/15-mission-maps.md','doc_link');
INSERT INTO "artifact_dependencies" VALUES('docs/assets/README.md','docs/assets/16-asset-catalog.md','doc_link');
CREATE TABLE artifacts (
    path         TEXT PRIMARY KEY,                 -- repo-relative POSIX path
    kind         TEXT NOT NULL CHECK (kind IN
                 ('script','scene','resource','test','doc','tool','config','asset','other')),
    module       TEXT NOT NULL,                    -- e.g. 'flight', 'core', 'docs', 'tools'
    status       TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','deleted')),
    created_run  INTEGER REFERENCES runs(id),
    last_run     INTEGER REFERENCES runs(id)
);
INSERT INTO "artifacts" VALUES('CLAUDE.md','doc','root','active',1,1);
INSERT INTO "artifacts" VALUES('README.md','doc','root','active',1,3);
INSERT INTO "artifacts" VALUES('tools/impl_index.py','tool','tools','active',1,1);
INSERT INTO "artifacts" VALUES('tools/sync_backlog.py','tool','tools','active',1,1);
INSERT INTO "artifacts" VALUES('docs/01-game-design.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/02-tech-stack.md','doc','docs','active',1,4);
INSERT INTO "artifacts" VALUES('docs/03-architecture.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/04-aircraft-units.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/05-campaign-missions.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/06-controls-ux.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/07-performance-budgets.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/08-build-release.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/09-testing-qa.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/10-roadmap.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M0-foundation.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M1-flight.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M2-combat.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M3-missions.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M4-roles-ground.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M5-campaign.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M6-mobile-perf.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M7-content.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/backlog/M8-release.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/development/README.md','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('docs/development/implementation_index.sqlite3-journal','doc','docs','active',1,1);
INSERT INTO "artifacts" VALUES('.github/pull_request_template.md','config','ci','active',1,1);
INSERT INTO "artifacts" VALUES('assets/README.md','asset','assets','active',2,2);
INSERT INTO "artifacts" VALUES('source_assets/README.md','asset','source_assets','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/11-art-bible.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/12-vfx-animation-video.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/13-audio.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/14-ui.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/15-mission-maps.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/16-asset-catalog.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('docs/assets/README.md','doc','docs','active',2,2);
INSERT INTO "artifacts" VALUES('assets/ui/icons/ui_neu_placeholder.png','asset','ui','active',3,3);
INSERT INTO "artifacts" VALUES('tools/make_placeholder_png.py','tool','tools','active',3,3);
INSERT INTO "artifacts" VALUES('.gitattributes','other','root','deleted',3,3);
INSERT INTO "artifacts" VALUES('.gitignore','other','root','deleted',3,3);
INSERT INTO "artifacts" VALUES('ASSETS_LICENSES.md','doc','root','deleted',3,3);
INSERT INTO "artifacts" VALUES('CHANGELOG.md','doc','root','deleted',3,3);
INSERT INTO "artifacts" VALUES('project.godot','config','root','active',4,4);
INSERT INTO "artifacts" VALUES('src/ui/boot/boot.gd','script','ui','active',4,4);
INSERT INTO "artifacts" VALUES('src/ui/boot/boot.tscn','scene','ui','active',4,4);
INSERT INTO "artifacts" VALUES('src/ui/main_menu/main_menu.gd','script','ui','active',4,4);
INSERT INTO "artifacts" VALUES('src/ui/main_menu/main_menu.tscn','scene','ui','active',4,4);
INSERT INTO "artifacts" VALUES('assets/ui/icons/ui_neu_placeholder.png.import','asset','ui','deleted',4,4);
INSERT INTO "artifacts" VALUES('content/aircraft/.gitkeep','other','aircraft','deleted',4,4);
INSERT INTO "artifacts" VALUES('content/campaign/.gitkeep','other','campaign','deleted',4,4);
INSERT INTO "artifacts" VALUES('content/missions/.gitkeep','other','missions','deleted',4,4);
INSERT INTO "artifacts" VALUES('content/units/.gitkeep','other','units','deleted',4,4);
INSERT INTO "artifacts" VALUES('content/weapons/.gitkeep','other','weapons','deleted',4,4);
INSERT INTO "artifacts" VALUES('icon.svg','other','root','deleted',4,4);
INSERT INTO "artifacts" VALUES('icon.svg.import','other','root','deleted',4,4);
INSERT INTO "artifacts" VALUES('packaging/flatpak/.gitkeep','config','packaging','deleted',4,4);
INSERT INTO "artifacts" VALUES('packaging/linux/.gitkeep','config','packaging','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/ai/.gitkeep','other','ai','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/campaign/.gitkeep','other','campaign','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/combat/.gitkeep','other','combat','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/core/.gitkeep','other','core','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/data/.gitkeep','other','data','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/flight/.gitkeep','other','flight','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/input/.gitkeep','other','input','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/mission/.gitkeep','other','mission','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/ui/boot/boot.gd.uid','other','ui','deleted',4,4);
INSERT INTO "artifacts" VALUES('src/ui/main_menu/main_menu.gd.uid','other','ui','deleted',4,4);
INSERT INTO "artifacts" VALUES('tests/integration/.gitkeep','test','integration','deleted',4,4);
INSERT INTO "artifacts" VALUES('tests/mission_smoke/.gitkeep','test','mission_smoke','deleted',4,4);
INSERT INTO "artifacts" VALUES('tests/unit/.gitkeep','test','unit','deleted',4,4);
INSERT INTO "artifacts" VALUES('tools/lint.sh','tool','tools','active',5,5);
INSERT INTO "artifacts" VALUES('gdlintrc','other','root','active',5,5);
INSERT INTO "artifacts" VALUES('requirements-dev.txt','other','root','active',5,5);
CREATE TABLE decisions (
    id       TEXT PRIMARY KEY,                     -- 'ADR-001', 'D-5'
    title    TEXT NOT NULL,
    status   TEXT NOT NULL CHECK (status IN ('proposed','accepted','superseded','open','decided')),
    doc_path TEXT NOT NULL
);
INSERT INTO "decisions" VALUES('ADR-001','Pseudo-3D: 3D scene, oblique camera, altitude bands','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-002','Typed GDScript as primary language','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-003','Arcade kinematic flight model','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-004','Data-driven content via Godot Resource','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-005','Renderer: Mobile + Compatibility fallback','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-006','GDExtension only with evidence','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-007','Linux distribution via Flatpak','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-008','iOS build on macOS CI runner','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-009','Determinism and seeded randomness','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('ADR-010','Save data format: atomic JSON with schema version','accepted','docs/02-tech-stack.md');
INSERT INTO "decisions" VALUES('D-1','Final public title','open','docs/01-game-design.md');
INSERT INTO "decisions" VALUES('D-2','Business model','open','docs/01-game-design.md');
INSERT INTO "decisions" VALUES('D-3','Red campaign in v1.0 or post-launch','open','docs/01-game-design.md');
INSERT INTO "decisions" VALUES('D-4','Tilt controls offered','open','docs/01-game-design.md');
INSERT INTO "decisions" VALUES('D-5','Code license GPL-2.0 (App Store exception pending)','decided','docs/01-game-design.md');
CREATE TABLE issue_artifacts (
    issue_id TEXT NOT NULL REFERENCES issues(id),
    path     TEXT NOT NULL REFERENCES artifacts(path),
    run_id   INTEGER NOT NULL REFERENCES runs(id),
    PRIMARY KEY (issue_id, path, run_id)
);
INSERT INTO "issue_artifacts" VALUES('M0-01','.gitattributes',3);
INSERT INTO "issue_artifacts" VALUES('M0-01','.gitignore',3);
INSERT INTO "issue_artifacts" VALUES('M0-01','ASSETS_LICENSES.md',3);
INSERT INTO "issue_artifacts" VALUES('M0-01','CHANGELOG.md',3);
INSERT INTO "issue_artifacts" VALUES('M0-01','README.md',3);
INSERT INTO "issue_artifacts" VALUES('M0-01','assets/ui/icons/ui_neu_placeholder.png',3);
INSERT INTO "issue_artifacts" VALUES('M0-01','tools/make_placeholder_png.py',3);
INSERT INTO "issue_artifacts" VALUES('M0-02','assets/ui/icons/ui_neu_placeholder.png.import',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','content/aircraft/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','content/campaign/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','content/missions/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','content/units/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','content/weapons/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','docs/02-tech-stack.md',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','icon.svg',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','icon.svg.import',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','packaging/flatpak/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','packaging/linux/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','project.godot',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ai/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/campaign/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/combat/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/core/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/data/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/flight/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/input/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/mission/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ui/boot/boot.gd',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ui/boot/boot.gd.uid',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ui/boot/boot.tscn',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ui/main_menu/main_menu.gd',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ui/main_menu/main_menu.gd.uid',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','src/ui/main_menu/main_menu.tscn',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','tests/integration/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','tests/mission_smoke/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-02','tests/unit/.gitkeep',4);
INSERT INTO "issue_artifacts" VALUES('M0-03','gdlintrc',5);
INSERT INTO "issue_artifacts" VALUES('M0-03','requirements-dev.txt',5);
INSERT INTO "issue_artifacts" VALUES('M0-03','tools/lint.sh',5);
CREATE TABLE issue_dependencies (
    issue_id      TEXT NOT NULL REFERENCES issues(id) ON DELETE CASCADE,
    depends_on_id TEXT NOT NULL REFERENCES issues(id) ON DELETE CASCADE,
    PRIMARY KEY (issue_id, depends_on_id),
    CHECK (issue_id <> depends_on_id)
);
INSERT INTO "issue_dependencies" VALUES('M0-02','M0-01');
INSERT INTO "issue_dependencies" VALUES('M0-03','M0-02');
INSERT INTO "issue_dependencies" VALUES('M0-04','M0-02');
INSERT INTO "issue_dependencies" VALUES('M0-05','M0-04');
INSERT INTO "issue_dependencies" VALUES('M0-06','M0-03');
INSERT INTO "issue_dependencies" VALUES('M0-06','M0-04');
INSERT INTO "issue_dependencies" VALUES('M0-07','M0-06');
INSERT INTO "issue_dependencies" VALUES('M0-08','M0-06');
INSERT INTO "issue_dependencies" VALUES('M0-09','M0-01');
INSERT INTO "issue_dependencies" VALUES('M0-10','M0-02');
INSERT INTO "issue_dependencies" VALUES('M1-01','M0-05');
INSERT INTO "issue_dependencies" VALUES('M1-02','M0-05');
INSERT INTO "issue_dependencies" VALUES('M1-03','M1-01');
INSERT INTO "issue_dependencies" VALUES('M1-03','M1-02');
INSERT INTO "issue_dependencies" VALUES('M1-04','M1-03');
INSERT INTO "issue_dependencies" VALUES('M1-05','M1-03');
INSERT INTO "issue_dependencies" VALUES('M1-06','M1-05');
INSERT INTO "issue_dependencies" VALUES('M1-07','M1-05');
INSERT INTO "issue_dependencies" VALUES('M1-08','M1-02');
INSERT INTO "issue_dependencies" VALUES('M1-09','M1-02');
INSERT INTO "issue_dependencies" VALUES('M1-10','M1-09');
INSERT INTO "issue_dependencies" VALUES('M1-11','M1-03');
INSERT INTO "issue_dependencies" VALUES('M2-01','M1-03');
INSERT INTO "issue_dependencies" VALUES('M2-02','M2-01');
INSERT INTO "issue_dependencies" VALUES('M2-03','M2-02');
INSERT INTO "issue_dependencies" VALUES('M2-04','M2-02');
INSERT INTO "issue_dependencies" VALUES('M2-05','M2-03');
INSERT INTO "issue_dependencies" VALUES('M2-06','M2-03');
INSERT INTO "issue_dependencies" VALUES('M2-06','M2-04');
INSERT INTO "issue_dependencies" VALUES('M2-07','M2-01');
INSERT INTO "issue_dependencies" VALUES('M2-08','M2-03');
INSERT INTO "issue_dependencies" VALUES('M2-09','M2-05');
INSERT INTO "issue_dependencies" VALUES('M2-09','M2-06');
INSERT INTO "issue_dependencies" VALUES('M2-09','M2-07');
INSERT INTO "issue_dependencies" VALUES('M2-10','M2-08');
INSERT INTO "issue_dependencies" VALUES('M2-11','M2-08');
INSERT INTO "issue_dependencies" VALUES('M3-01','M2-01');
INSERT INTO "issue_dependencies" VALUES('M3-02','M3-01');
INSERT INTO "issue_dependencies" VALUES('M3-03','M3-01');
INSERT INTO "issue_dependencies" VALUES('M3-03','M3-02');
INSERT INTO "issue_dependencies" VALUES('M3-04','M3-03');
INSERT INTO "issue_dependencies" VALUES('M3-05','M3-01');
INSERT INTO "issue_dependencies" VALUES('M3-06','M3-03');
INSERT INTO "issue_dependencies" VALUES('M3-07','M3-03');
INSERT INTO "issue_dependencies" VALUES('M3-08','M3-06');
INSERT INTO "issue_dependencies" VALUES('M3-08','M3-07');
INSERT INTO "issue_dependencies" VALUES('M3-09','M3-08');
INSERT INTO "issue_dependencies" VALUES('M3-10','M3-08');
INSERT INTO "issue_dependencies" VALUES('M3-11','M3-03');
INSERT INTO "issue_dependencies" VALUES('M3-12','M3-06');
INSERT INTO "issue_dependencies" VALUES('M4-01','M3-09');
INSERT INTO "issue_dependencies" VALUES('M4-02','M2-02');
INSERT INTO "issue_dependencies" VALUES('M4-03','M3-07');
INSERT INTO "issue_dependencies" VALUES('M4-04','M3-04');
INSERT INTO "issue_dependencies" VALUES('M4-05','M2-04');
INSERT INTO "issue_dependencies" VALUES('M4-05','M2-05');
INSERT INTO "issue_dependencies" VALUES('M4-06','M2-06');
INSERT INTO "issue_dependencies" VALUES('M4-07','M1-05');
INSERT INTO "issue_dependencies" VALUES('M4-08','M4-01');
INSERT INTO "issue_dependencies" VALUES('M4-08','M4-02');
INSERT INTO "issue_dependencies" VALUES('M4-09','M4-03');
INSERT INTO "issue_dependencies" VALUES('M4-09','M4-04');
INSERT INTO "issue_dependencies" VALUES('M4-10','M0-10');
INSERT INTO "issue_dependencies" VALUES('M4-10','M1-05');
INSERT INTO "issue_dependencies" VALUES('M4-11','M2-06');
INSERT INTO "issue_dependencies" VALUES('M4-11','M0-10');
INSERT INTO "issue_dependencies" VALUES('M4-12','M0-10');
INSERT INTO "issue_dependencies" VALUES('M5-01','M0-05');
INSERT INTO "issue_dependencies" VALUES('M5-02','M5-01');
INSERT INTO "issue_dependencies" VALUES('M5-02','M3-03');
INSERT INTO "issue_dependencies" VALUES('M5-03','M5-02');
INSERT INTO "issue_dependencies" VALUES('M5-03','M4-03');
INSERT INTO "issue_dependencies" VALUES('M5-04','M5-02');
INSERT INTO "issue_dependencies" VALUES('M5-05','M5-04');
INSERT INTO "issue_dependencies" VALUES('M5-06','M4-04');
INSERT INTO "issue_dependencies" VALUES('M5-07','M4-02');
INSERT INTO "issue_dependencies" VALUES('M5-08','M4-06');
INSERT INTO "issue_dependencies" VALUES('M5-09','M5-01');
INSERT INTO "issue_dependencies" VALUES('M5-10','M5-06');
INSERT INTO "issue_dependencies" VALUES('M5-10','M5-07');
INSERT INTO "issue_dependencies" VALUES('M5-10','M5-08');
INSERT INTO "issue_dependencies" VALUES('M5-11','M0-10');
INSERT INTO "issue_dependencies" VALUES('M5-11','M5-05');
INSERT INTO "issue_dependencies" VALUES('M6-01','M1-10');
INSERT INTO "issue_dependencies" VALUES('M6-01','M0-06');
INSERT INTO "issue_dependencies" VALUES('M6-02','M0-06');
INSERT INTO "issue_dependencies" VALUES('M6-03','M3-06');
INSERT INTO "issue_dependencies" VALUES('M6-04','M6-03');
INSERT INTO "issue_dependencies" VALUES('M6-05','M3-11');
INSERT INTO "issue_dependencies" VALUES('M6-06','M6-05');
INSERT INTO "issue_dependencies" VALUES('M6-07','M3-07');
INSERT INTO "issue_dependencies" VALUES('M6-08','M5-04');
INSERT INTO "issue_dependencies" VALUES('M6-09','M1-08');
INSERT INTO "issue_dependencies" VALUES('M7-01','M1-07');
INSERT INTO "issue_dependencies" VALUES('M7-02','M3-01');
INSERT INTO "issue_dependencies" VALUES('M7-03','M5-05');
INSERT INTO "issue_dependencies" VALUES('M7-03','M7-01');
INSERT INTO "issue_dependencies" VALUES('M7-04','M7-03');
INSERT INTO "issue_dependencies" VALUES('M7-04','M4-05');
INSERT INTO "issue_dependencies" VALUES('M7-05','M7-04');
INSERT INTO "issue_dependencies" VALUES('M7-06','M3-06');
INSERT INTO "issue_dependencies" VALUES('M7-07','M3-06');
INSERT INTO "issue_dependencies" VALUES('M7-08','M5-09');
INSERT INTO "issue_dependencies" VALUES('M7-09','M5-09');
INSERT INTO "issue_dependencies" VALUES('M7-10','M7-05');
INSERT INTO "issue_dependencies" VALUES('M7-11','M7-05');
INSERT INTO "issue_dependencies" VALUES('M7-11','M7-06');
INSERT INTO "issue_dependencies" VALUES('M8-01','M0-08');
INSERT INTO "issue_dependencies" VALUES('M8-02','M0-08');
INSERT INTO "issue_dependencies" VALUES('M8-05','M8-03');
INSERT INTO "issue_dependencies" VALUES('M8-07','M6-06');
INSERT INTO "issue_dependencies" VALUES('M8-07','M7-05');
INSERT INTO "issue_dependencies" VALUES('M8-07','M8-01');
INSERT INTO "issue_dependencies" VALUES('M8-08','M8-07');
INSERT INTO "issue_dependencies" VALUES('M8-08','M8-05');
INSERT INTO "issue_dependencies" VALUES('M8-08','M8-04');
CREATE TABLE issues (
    id           TEXT PRIMARY KEY,                 -- 'M1-03'
    milestone_id TEXT NOT NULL REFERENCES milestones(id),
    title        TEXT NOT NULL,
    labels       TEXT NOT NULL DEFAULT '[]',       -- JSON array
    gh_number    INTEGER,
    status       TEXT NOT NULL DEFAULT 'planned'
                 CHECK (status IN ('planned','in_progress','done','blocked','dropped')),
    updated_at   TEXT NOT NULL
);
INSERT INTO "issues" VALUES('M0-01','M0','Repository hygiene: license, .gitignore, .gitattributes, Git LFS','["area:ci", "prio:P0", "size:S", "type:tech"]',1,'done','2026-12-13T17:29:00+00:00');
INSERT INTO "issues" VALUES('M0-02','M0','Create Godot 4.8 project skeleton and directory layout','["area:core", "prio:P0", "size:S", "type:tech"]',2,'done','2026-12-13T17:29:52+00:00');
INSERT INTO "issues" VALUES('M0-03','M0','Lint and format tooling (gdtoolkit)','["area:ci", "prio:P0", "size:S", "type:tech"]',3,'done','2026-12-13T17:30:18+00:00');
INSERT INTO "issues" VALUES('M0-04','M0','Test framework: gdUnit4 headless','["area:ci", "prio:P0", "size:M", "type:test"]',4,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M0-05','M0','Core autoloads: Rng, GameClock, Settings, SceneRouter, EventLog','["area:core", "prio:P0", "size:M", "type:feature"]',5,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M0-06','M0','CI workflow: lint, import, tests','["area:ci", "prio:P0", "size:M", "type:tech"]',6,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M0-07','M0','Architecture conformance check','["area:ci", "prio:P1", "size:S", "type:tech"]',7,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M0-08','M0','Linux export preset and CI artifact','["area:platform", "prio:P0", "size:M", "type:tech"]',8,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M0-09','M0','Issue templates; keep CLAUDE.md commands in sync','["area:ci", "prio:P1", "size:S", "type:docs"]',9,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-01','M1','Data resources: AircraftDef and AltitudeBand','["area:flight", "prio:P0", "size:S", "type:feature"]',10,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-02','M1','ControlIntent and InputSource abstraction','["area:input", "prio:P0", "size:S", "type:feature"]',11,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-03','M1','FlightModel: kinematic arcade flight','["area:flight", "prio:P0", "size:L", "type:feature"]',12,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-04','M1','Altitude band transitions','["area:flight", "prio:P0", "size:M", "type:feature"]',13,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-05','M1','Aircraft scene and placeholder model','["area:art", "prio:P0", "size:S", "type:content"]',14,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-06','M1','CameraRig: oblique chase camera','["area:flight", "prio:P0", "size:M", "type:feature"]',15,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-07','M1','Test map: terrain, sky, lighting','["area:art", "prio:P1", "size:M", "type:content"]',16,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-08','M1','Keyboard and gamepad input sources','["area:input", "prio:P0", "size:S", "type:feature"]',17,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-09','M1','Touch controls: floating stick and buttons','["area:input", "prio:P0", "size:M", "type:feature"]',18,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-10','M1','Android debug export on a real device','["area:platform", "prio:P0", "size:M", "type:tech"]',19,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M1-11','M1','Debug overlay','["area:ui", "prio:P1", "size:S", "type:feature"]',20,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-01','M2','Team, Health and DamageInfo','["area:combat", "prio:P0", "size:S", "type:feature"]',21,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-02','M2','WeaponDef and projectile pool','["area:combat", "prio:P0", "size:M", "type:feature"]',22,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-03','M2','Guns and aim assist cone','["area:combat", "prio:P0", "size:M", "type:feature"]',23,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-04','M2','IR missiles, lock-on and flares','["area:combat", "prio:P0", "size:M", "type:feature"]',24,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-05','M2','Ground AA gun unit','["area:combat", "prio:P0", "size:M", "type:feature"]',25,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-06','M2','AI pilot: behaviour states and utility scoring','["area:ai", "prio:P0", "size:L", "type:feature"]',26,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-07','M2','Death, explosion and respawn flow in sandbox','["area:combat", "prio:P0", "size:S", "type:feature"]',27,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-08','M2','Combat VFX and SFX baseline','["area:audio", "prio:P1", "size:M", "type:content"]',28,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M2-09','M2','Dogfight sandbox scene','["area:combat", "prio:P0", "size:S", "type:feature"]',29,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-01','M3','MissionDef, ObjectiveDef, TriggerDef, SpawnGroupDef resources','["area:mission", "prio:P0", "size:M", "type:feature"]',30,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-02','M3','Map markers: SpawnMarker3D, AreaMarker3D, LanePath3D, CapturePoint3D','["area:mission", "prio:P0", "size:S", "type:feature"]',31,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-03','M3','MissionDirector: tick order, objective and trigger evaluation','["area:mission", "prio:P0", "size:L", "type:feature"]',32,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-04','M3','Spawner with pooling','["area:mission", "prio:P0", "size:M", "type:feature"]',33,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-05','M3','Content validator (headless) in CI','["area:ci", "prio:P0", "size:M", "type:test"]',34,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-06','M3','Mission HUD','["area:ui", "prio:P0", "size:L", "type:feature"]',35,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-07','M3','Briefing, pause and results screens','["area:ui", "prio:P0", "size:M", "type:feature"]',36,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-08','M3','Mission M00 — Tutorial "First Flight"','["area:mission", "prio:P0", "size:M", "type:content"]',37,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-09','M3','Mission M01 — "Eyes on the River" (recon) using temporary recon camera','["area:mission", "prio:P0", "size:M", "type:content"]',38,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-10','M3','Mission M02 — "Morning Raid" (intercept)','["area:mission", "prio:P0", "size:M", "type:content"]',39,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M3-11','M3','Mission smoke-test harness','["area:ci", "prio:P0", "size:M", "type:test"]',40,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-01','M4','Scout kit: recon camera, mark, long radar','["area:combat", "prio:P0", "size:M", "type:feature"]',41,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-02','M4','Bomber kit: bombs, bomb sight, rear turret','["area:combat", "prio:P0", "size:L", "type:feature"]',42,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-03','M4','Hangar: aircraft and loadout selection','["area:ui", "prio:P0", "size:M", "type:feature"]',43,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-04','M4','Ground battle: lanes, capture points, ground units','["area:ai", "prio:P0", "size:L", "type:feature"]',44,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-05','M4','SAM site and radar station','["area:combat", "prio:P1", "size:M", "type:feature"]',45,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-06','M4','Allied AI wingmen and simple commands','["area:ai", "prio:P1", "size:M", "type:feature"]',46,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-07','M4','Red faction aircraft and ground models','["area:art", "prio:P0", "size:L", "type:content"]',47,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-08','M4','Aircraft T1–T3 data for both factions','["area:combat", "prio:P0", "size:M", "type:content"]',48,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M4-09','M4','CAS test mission (all roles)','["area:mission", "prio:P0", "size:S", "type:content"]',49,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-01','M5','SaveService: atomic JSON, backups, schema migration','["area:core", "prio:P0", "size:M", "type:feature"]',50,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-02','M5','CampaignState and CampaignService','["area:campaign", "prio:P0", "size:M", "type:feature"]',51,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-03','M5','Economy and upgrades','["area:campaign", "prio:P0", "size:M", "type:feature"]',52,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-04','M5','Campaign map UI and front line','["area:ui", "prio:P0", "size:L", "type:feature"]',53,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-05','M5','CampaignDef for Act I and unlock rules','["area:campaign", "prio:P0", "size:S", "type:content"]',54,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-06','M5','Mission M03 — "Hold the Ford" (CAS)','["area:mission", "prio:P0", "size:M", "type:content"]',55,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-07','M5','Mission M04 — "Fuel Depot" (strike)','["area:mission", "prio:P0", "size:M", "type:content"]',56,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-08','M5','Mission M05 — "Bridgehead" (escort, Act I finale)','["area:mission", "prio:P0", "size:M", "type:content"]',57,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-09','M5','Main menu, settings screen and continue flow','["area:ui", "prio:P0", "size:M", "type:feature"]',58,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M5-10','M5','Act I playtest and balance pass','["area:mission", "prio:P1", "size:M", "type:test"]',59,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-01','M6','Android release pipeline (AAB + APK) in CI','["area:platform", "prio:P0", "size:M", "type:tech"]',60,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-02','M6','iOS pipeline on macOS runner','["area:platform", "prio:P0", "size:L", "type:tech"]',61,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-03','M6','Quality tiers and auto-detection','["area:platform", "prio:P0", "size:M", "type:feature"]',62,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-04','M6','Runtime tier controller (dynamic quality step-down)','["area:platform", "prio:P1", "size:S", "type:feature"]',63,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-05','M6','Performance benchmark scene and recording','["area:platform", "prio:P0", "size:M", "type:test"]',64,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-06','M6','Optimisation pass to meet budgets','["area:platform", "prio:P0", "size:L", "type:tech"]',65,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-07','M6','Mobile lifecycle: pause, audio focus, thermal and battery','["area:platform", "prio:P0", "size:M", "type:feature"]',66,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-08','M6','Tablet and aspect-ratio layout pass','["area:ui", "prio:P1", "size:M", "type:feature"]',67,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M6-09','M6','Gamepad support on mobile','["area:input", "prio:P2", "size:S", "type:feature"]',68,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-01','M7','Biome kits: Iron Valley, Ash Coast, Red Citadel','["area:art", "prio:P0", "size:L", "type:content"]',69,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-02','M7','Weather and night lighting','["area:mission", "prio:P1", "size:M", "type:feature"]',70,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-03','M7','Act II missions M06–M10','["area:mission", "prio:P0", "size:L", "type:content"]',71,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-04','M7','Act III missions M11–M15','["area:mission", "prio:P0", "size:L", "type:content"]',72,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-05','M7','Act IV missions M16–M20 incl. multi-stage finale','["area:mission", "prio:P0", "size:L", "type:content"]',73,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-06','M7','Music system and soundtrack','["area:audio", "prio:P1", "size:M", "type:content"]',74,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-07','M7','Radio chatter and subtitles','["area:audio", "prio:P2", "size:M", "type:content"]',75,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-08','M7','Localisation PL + EN','["area:ui", "prio:P0", "size:M", "type:feature"]',76,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-09','M7','Accessibility features','["area:ui", "prio:P0", "size:M", "type:feature"]',77,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M7-10','M7','Full-campaign balance pass','["area:campaign", "prio:P1", "size:M", "type:test"]',78,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-01','M8','Flatpak package for Debian and Fedora','["area:platform", "prio:P0", "size:M", "type:tech"]',79,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-02','M8','Portable Linux tar.gz with user-local installer','["area:platform", "prio:P1", "size:S", "type:tech"]',80,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-03','M8','Final title, branding and icon','["area:art", "prio:P0", "size:M", "type:content"]',81,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-04','M8','Privacy policy, store data-safety and age rating','["area:platform", "prio:P0", "size:S", "type:docs"]',82,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-05','M8','Store listings: Google Play and App Store','["area:platform", "prio:P0", "size:M", "type:content"]',83,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-06','M8','Crash and error reporting decision','["area:core", "prio:P1", "size:S", "type:tech"]',84,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-07','M8','Release QA matrix pass','["area:platform", "prio:P0", "size:L", "type:test"]',85,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M8-08','M8','Tag v1.0.0 and publish','["area:ci", "prio:P0", "size:S", "type:tech"]',86,'planned','2026-12-13T17:09:22+00:00');
INSERT INTO "issues" VALUES('M0-10','M0','Asset pipeline: folders, import presets, naming check','["area:art", "prio:P0", "size:M", "type:tech"]',88,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M2-10','M2','VFX library: combat effects and FxPool','["area:art", "prio:P0", "size:L", "type:content"]',89,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M2-11','M2','Core SFX library and audio buses','["area:audio", "prio:P0", "size:M", "type:content"]',90,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M3-12','M3','UI kit: theme, fonts, HUD components, icon set v1, UI sounds','["area:ui", "prio:P0", "size:L", "type:content"]',91,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M4-10','M4','Blue aircraft roster models T1–T3','["area:art", "prio:P0", "size:L", "type:content"]',92,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M4-11','M4','Drone models and drone behaviours','["area:ai", "prio:P1", "size:L", "type:feature"]',93,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M4-12','M4','Weapon and munition models','["area:art", "prio:P1", "size:M", "type:content"]',94,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M5-11','M5','Border Skies biome kit and Act I maps art pass','["area:art", "prio:P0", "size:L", "type:content"]',95,'planned','2026-12-13T17:20:00+00:00');
INSERT INTO "issues" VALUES('M7-11','M7','Real-time cinematics: intro, act intros/outros, finale; store trailer capture','["area:art", "prio:P1", "size:L", "type:content"]',96,'planned','2026-12-13T17:20:00+00:00');
CREATE TABLE meta (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);
INSERT INTO "meta" VALUES('created_at','2026-12-13T17:09:20+00:00');
INSERT INTO "meta" VALUES('schema_version','1');
INSERT INTO "meta" VALUES('engine','Godot 4.8.x-stable');
CREATE TABLE milestones (
    id          TEXT PRIMARY KEY,                  -- 'M0'
    title       TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    gh_number   INTEGER
);
INSERT INTO "milestones" VALUES('M0','M0 — Foundation','Godot 4.8 project skeleton, repository hygiene, lint, tests, CI and Linux export. Exit: CI green, Linux artifact produced.',1);
INSERT INTO "milestones" VALUES('M1','M1 — Flight Prototype','Arcade flight model, altitude bands, camera rig, input sources (touch, gamepad, keyboard) and a first Android debug build. Exit: fighter flyable on test map on Linux and an Android device.',2);
INSERT INTO "milestones" VALUES('M2','M2 — Combat Core','Teams, health and damage, guns, missiles, AA, enemy fighter AI, death and respawn in a sandbox. Exit: dogfight sandbox playable.',3);
INSERT INTO "milestones" VALUES('M3','M3 — Missions & Vertical Slice','Mission data model, objectives, triggers, spawner, HUD, briefing and results, content validator. Exit: tutorial + M01 + M02 playable start to results on Linux and Android.',4);
INSERT INTO "milestones" VALUES('M4','M4 — Roles & Ground War','Full scout, fighter and bomber kits, ground battle simulation with capture points, allied AI wingmen, Red faction aircraft. Exit: all three roles playable in a CAS test mission.',5);
INSERT INTO "milestones" VALUES('M5','M5 — Campaign & Progression (Act I)','Save system, campaign state, economy, upgrades, unlocks, campaign map, and the complete Act I (M00–M05). Exit: Act I playable end to end with persistent progress.',6);
INSERT INTO "milestones" VALUES('M6','M6 — Mobile Platforms & Performance','Android AAB and iOS IPA pipelines, quality tiers, performance budgets on reference devices, mobile lifecycle handling. Exit: signed builds from CI, budgets met on reference devices.',7);
INSERT INTO "milestones" VALUES('M7','M7 — Content Complete','Acts II–IV (M06–M20), biomes, weather and night, music and voice/radio, localisation PL/EN, accessibility. Exit: full campaign playable, all missions validated and smoke-tested.',8);
INSERT INTO "milestones" VALUES('M8','M8 — Release Candidate','Linux packaging (Flatpak + tar.gz), store submissions, legal and privacy, final QA matrix. Exit: v1.0.0-rc builds on all platforms pass the release checklist.',9);
CREATE TABLE runs (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    issue_id     TEXT REFERENCES issues(id),       -- NULL for planning / maintenance runs
    kind         TEXT NOT NULL DEFAULT 'implementation'
                 CHECK (kind IN ('planning','implementation','fix','refactor','maintenance')),
    branch       TEXT,
    base_ref     TEXT,
    commit_sha   TEXT,
    pr_number    INTEGER,
    agent        TEXT NOT NULL,
    started_at   TEXT NOT NULL,
    finished_at  TEXT,
    outcome      TEXT CHECK (outcome IN ('done','partial','failed','abandoned')),
    summary      TEXT NOT NULL DEFAULT '',
    tests_passed INTEGER,
    tests_failed INTEGER,
    CHECK (finished_at IS NULL OR outcome IS NOT NULL)
);
INSERT INTO "runs" VALUES(1,NULL,'planning','docs/game-plan',NULL,'4396a5327c27132d73c6fdbbeee5de918a34c6e3bb0cb60e311edff08eb26e58',87,'claude','2026-12-13T17:10:10+00:00','2026-12-13T17:10:10+00:00','done','Planning baseline: GDD, stack ADRs, architecture, backlog M0-M8 (86 issues), sync and index tooling',NULL,NULL);
INSERT INTO "runs" VALUES(2,NULL,'planning','docs/asset-specs',NULL,'12fc752358af8c75a4bebf8223b329ea90ed1ff24877d6f9ef72a98212799130',NULL,'claude','2026-12-13T17:20:00+00:00','2026-12-13T17:20:00+00:00','done','Asset specifications: art bible, VFX/animation/video, audio, UI, mission maps, asset catalogue; asset folder tree; 9 asset production issues',NULL,NULL);
INSERT INTO "runs" VALUES(3,'M0-01','implementation','m0/M0-01-repo-hygiene','origin/docs/asset-specs','96ace1e3d6fee92743318b5329fde70cb5df1c9395831e43c7e4778dabaeb763',NULL,'claude','2026-12-13T17:27:10+00:00','2026-12-13T17:29:00+00:00','done','Git ignore and attributes (LFS for art/audio/video/fonts), ASSETS_LICENSES.md, CHANGELOG.md, SPDX convention, placeholder PNG generator; test PNG stored in LFS.',NULL,NULL);
INSERT INTO "runs" VALUES(4,'M0-02','implementation','m0/M0-02-project-skeleton','origin/m0/M0-01-repo-hygiene','8783a4028f3967140b01a4cae06c59282d6c632990af820d73bac29792a3d506',NULL,'claude','2026-12-13T17:29:15+00:00','2026-12-13T17:29:52+00:00','done','Godot 4.8 project (Mobile renderer with OpenGL3 fallback, 60 Hz physics, typed warnings as errors), boot scene and placeholder main menu, architecture directory layout.',NULL,NULL);
INSERT INTO "runs" VALUES(5,'M0-03','implementation','m0/M0-03-lint','origin/m0/M0-02-project-skeleton','7b9fe75fd3c6a9cdae70682da520d64f5f78588925dcb8655c3118cac7c43e14',NULL,'claude','2026-12-13T17:30:00+00:00','2026-12-13T17:30:18+00:00','done','gdtoolkit 4.8.0 pinned, gdlintrc, tools/lint.sh running gdformat --check and gdlint with non-zero exit on problems.',NULL,NULL);
CREATE TABLE symbols (
    path TEXT NOT NULL REFERENCES artifacts(path),
    name TEXT NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('class_name','func','signal','const','enum','export','autoload')),
    line INTEGER NOT NULL,
    PRIMARY KEY (path, name, kind)
);
INSERT INTO "symbols" VALUES('src/ui/boot/boot.gd','_ready','func',7);
INSERT INTO "symbols" VALUES('src/ui/boot/boot.gd','_go_to_main_menu','func',12);
INSERT INTO "symbols" VALUES('src/ui/boot/boot.gd','MAIN_MENU_SCENE','const',5);
INSERT INTO "symbols" VALUES('src/ui/main_menu/main_menu.gd','_ready','func',6);
INSERT INTO "symbols" VALUES('tools/impl_index.py','now','func',205);
INSERT INTO "symbols" VALUES('tools/impl_index.py','git','func',209);
INSERT INTO "symbols" VALUES('tools/impl_index.py','connect','func',216);
INSERT INTO "symbols" VALUES('tools/impl_index.py','ensure_schema','func',224);
INSERT INTO "symbols" VALUES('tools/impl_index.py','classify','func',237);
INSERT INTO "symbols" VALUES('tools/impl_index.py','iter_repo_files','func',272);
INSERT INTO "symbols" VALUES('tools/impl_index.py','res_to_rel','func',306);
INSERT INTO "symbols" VALUES('tools/impl_index.py','line_of','func',310);
INSERT INTO "symbols" VALUES('tools/impl_index.py','build_class_map','func',314);
INSERT INTO "symbols" VALUES('tools/impl_index.py','scan_file','func',324);
INSERT INTO "symbols" VALUES('tools/impl_index.py','rescan','func',388);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_init','func',418);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_import_backlog','func',423);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_run_start','func',468);
INSERT INTO "symbols" VALUES('tools/impl_index.py','git_changes','func',490);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_run_finish','func',514);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_record_planning','func',553);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_scan','func',572);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_status','func',580);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_deps','func',594);
INSERT INTO "symbols" VALUES('tools/impl_index.py','render_dump','func',623);
INSERT INTO "symbols" VALUES('tools/impl_index.py','write_dump','func',628);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_dump','func',632);
INSERT INTO "symbols" VALUES('tools/impl_index.py','cmd_check','func',637);
INSERT INTO "symbols" VALUES('tools/impl_index.py','main','func',659);
INSERT INTO "symbols" VALUES('tools/make_placeholder_png.py','png_bytes','func',16);
INSERT INTO "symbols" VALUES('tools/make_placeholder_png.py','parse_hex','func',29);
INSERT INTO "symbols" VALUES('tools/make_placeholder_png.py','main','func',39);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','_split_csv','func',82);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','parse_file','func',89);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','load_backlog','func',140);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','validate','func',149);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','label_color','func',195);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','render_body','func',247);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','sync','func',257);
INSERT INTO "symbols" VALUES('tools/sync_backlog.py','main','func',327);
CREATE INDEX idx_issue_dep_on ON issue_dependencies(depends_on_id);
CREATE INDEX idx_art_dep_to ON artifact_dependencies(to_path);
CREATE INDEX idx_changes_path ON artifact_changes(path);
CREATE INDEX idx_symbols_name ON symbols(name);
CREATE VIEW v_ready_issues AS
SELECT i.id, i.title, i.milestone_id
FROM issues i
WHERE i.status = 'planned'
  AND NOT EXISTS (
      SELECT 1 FROM issue_dependencies d JOIN issues p ON p.id = d.depends_on_id
      WHERE d.issue_id = i.id AND p.status <> 'done');
CREATE VIEW v_milestone_progress AS
SELECT m.id, m.title,
       COUNT(i.id)                                   AS total,
       SUM(CASE WHEN i.status = 'done' THEN 1 ELSE 0 END)        AS done,
       SUM(CASE WHEN i.status = 'in_progress' THEN 1 ELSE 0 END) AS in_progress
FROM milestones m LEFT JOIN issues i ON i.milestone_id = m.id
GROUP BY m.id ORDER BY CAST(SUBSTR(m.id, 2) AS INTEGER);
CREATE VIEW v_module_graph AS
SELECT fa.module AS from_module, COALESCE(ta.module, '?') AS to_module, COUNT(*) AS edges
FROM artifact_dependencies d
JOIN artifacts fa ON fa.path = d.from_path
LEFT JOIN artifacts ta ON ta.path = d.to_path
WHERE d.kind <> 'doc_link'
GROUP BY 1, 2;
CREATE VIEW v_dangling_dependencies AS
SELECT d.* FROM artifact_dependencies d
LEFT JOIN artifacts a ON a.path = d.to_path AND a.status = 'active'
WHERE a.path IS NULL;
DELETE FROM "sqlite_sequence";
INSERT INTO "sqlite_sequence" VALUES('runs',5);
COMMIT;
