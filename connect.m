function [VidObj, settings, connection, UutComHandle, connection_flag] = connect

%Initialize connection_flag
connection_flag = "FAIL";

%Create video object
VidObj= videoinput('dalsa', 1,'C:\Program Files\Teledyne DALSA\Sapera\CamFiles\User\KINGLET.ccf','Timeout',60);
triggerconfig(VidObj,'manual');
start(VidObj);

%Create a test object (an instance of the 'communicationTests' class)
testObj = communicationTests();

%Test video object
settings = get(VidObj);
testObj.test_settings(settings);

%COM init
UutComHandle = serial('COM2'); 
UutComHandle.BaudRate = 115200;
UutComHandle.ByteOrder = 'littleEndian'; %ByteOrder: [ {littleEndian} | bigEndian ] 
UutComHandle.Parity = 'none';  %Parity: [ {none} | odd | even | mark | space ]
fopen(UutComHandle);

% Flush stale data from serial buffer
if UutComHandle.BytesAvailable > 0
    fread(UutComHandle, UutComHandle.BytesAvailable);
end
pause(0.1);

connection = get(UutComHandle);

%COM object test
testObj.test_COM(connection);

%Ping test
testObj.test_ping(UutComHandle)
pause(0.5);

%Detector temperature test
testObj.test_detector_temp(UutComHandle)
pause(0.5);

%Exposure time test
Tint=0.028;  %detector's exposure time in seconds
testObj.test_operational_Tint(UutComHandle, Tint)
pause(0.5);

%Integration time test
testObj.test_Tint(UutComHandle, Tint)
pause(0.5);

%Tests pass/fail
connection_flag = "PASS";

end
