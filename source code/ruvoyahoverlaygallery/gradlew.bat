@echo off
rem Reuse the repository's existing Gradle wrapper, keeping this project independent.
call "%~dp0..\ruvoyahoverlayvehiclesetting\gradlew.bat" -p "%~dp0." %*
exit /b %ERRORLEVEL%
