objective: PersonalKnox — закрыть вехи roadmap 0.9.38 (свой NPC, регистрация тела, own-npc/own-restore) с проверяемым результатом и без слепых перезапусков
deliverable: work/PersonalKnox-dev/42/media/java/client/PersonalKnox.jar + отчёт dev-сценария
exit: strict

AC-1 | сборка Java-мода проходит | check: bash -lc 'cd work/PersonalKnox-dev && python3 tools/build.py' | neg: bash -lc 'cd work/PersonalKnox-dev && python3 tools/build.py --no-such-flag' | scope: work/PersonalKnox-dev | expected: exit=0

AC-2 | сборка worldgen проходит | check: bash -lc 'cd work/PersonalWorldGen-dev && python3 tools/build.py' | neg: bash -lc 'cd work/PersonalWorldGen-dev && python3 tools/build.py --no-such-flag' | scope: work/PersonalWorldGen-dev | expected: exit=0

AC-3 | сценарий own-npc завершился OK | check: bash -lc 'grep -q "\"status\":\"OK\"" /home/j0schi/Zomboid-dev/PersonalKnox/Lua/PersonalKnox-dev-scenario-result.json' | neg: bash -lc 'grep -q "NEVER_MATCHES" /home/j0schi/Zomboid-dev/PersonalKnox/Lua/PersonalKnox-dev-scenario-result.json' | expected: exit=0

AC-4 | NPC зарегистрирован в клетке и movingObjects | check: bash -lc 'grep -q "registered=true square=true squareMember=true" /home/j0schi/Zomboid-dev/PersonalKnox/console.txt' | neg: bash -lc 'grep -q "registered=false" /home/j0schi/Zomboid-dev/PersonalKnox/console.txt' | expected: exit=0

AC-5 | игра запускала именно собранный JAR | check: bash -lc 'h=$(sha256sum work/PersonalKnox-dev/42/media/java/client/PersonalKnox.jar | cut -d" " -f1); grep -q "$h" /home/j0schi/Zomboid-dev/PersonalKnox/dev-launch.json' | neg: bash -lc 'grep -q "0000000000000000000000000000000000000000000000000000000000000000" /home/j0schi/Zomboid-dev/PersonalKnox/dev-launch.json' | expected: exit=0

AC-6 | bodySync последнего прогона не хуже 40 мс | check: bash -lc 'v=$(grep -o "bodySyncMs=[0-9]*" /home/j0schi/Zomboid-dev/PersonalKnox/console.txt | tail -1 | cut -d= -f2); test "${v:-999}" -le 40' | neg: bash -lc 'test 999 -le 40' | expected: exit=0

