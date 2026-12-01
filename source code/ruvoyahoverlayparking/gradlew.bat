@echo off
rem Reuse the repository's existing Gradle wrapper.
call "%~dp0..\ruvoyahoverlayvehiclesetting\gradlew.bat" -p "%~dp0." %*
exit /b %ERRORLEVEL%
