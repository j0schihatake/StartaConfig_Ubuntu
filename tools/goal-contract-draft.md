objective: PersonalKnox — довести SQLite/фиксы NPC до проверяемого сценарием результата, не перезапуская игру после каждой мелкой правки
deliverable: work/PersonalKnox-dev/42/media/java/client/PersonalKnox.jar + отчёт сценария
exit: strict

AC-1 | сборка Java-мода проходит | check: bash -lc 'cd work/PersonalKnox-dev && python3 tools/build.py' | neg: bash -lc 'cd work/PersonalKnox-dev && python3 tools/build.py --no-such-flag' | scope: work/PersonalKnox-dev | expected: exit=0

AC-2 | сборка worldgen проходит | check: bash -lc 'cd work/PersonalWorldGen-dev && python3 tools/build.py' | neg: bash -lc 'cd work/PersonalWorldGen-dev && python3 tools/build.py --no-such-flag' | scope: work/PersonalWorldGen-dev | expected: exit=0

AC-3 | JAR собран не раньше последних исходников | check: bash -lc 'test work/PersonalKnox-dev/42/media/java/client/PersonalKnox.jar -nt work/PersonalKnox-dev/42/mod.info' | neg: bash -lc 'test work/PersonalKnox-dev/42/media/java/client/NOPE.jar -nt work/PersonalKnox-dev/42/mod.info' | scope: work/PersonalKnox-dev | expected: exit=0

AC-4 | сценарий игры завершился ok | check: bash -lc 'grep -q "\"result\": *\"ok\"" /home/j0schi/Zomboid-dev/PersonalKnox/Lua/PersonalKnox-dev-scenario-result.json' | neg: bash -lc 'grep -q "NEVER_MATCHES_ANYTHING" /home/j0schi/Zomboid-dev/PersonalKnox/Lua/PersonalKnox-dev-scenario-result.json' | expected: exit=0

AC-5 | план на 300 подзадач заполнен | check: bash -lc 'test "$(grep -c "^- \[x\]" work/deliverables/checklist.md 2>/dev/null || echo 0)" -ge 300' | neg: bash -lc 'test "$(grep -c "^- \[x\]" work/deliverables/NO_SUCH_FILE 2>/dev/null || echo 0)" -ge 300' | expected: exit=0
