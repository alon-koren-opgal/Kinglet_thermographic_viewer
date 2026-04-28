function [Rx] = pelicanDcomunication(UutComHandle,CmdName,CmdVal)
%pelicanDcomunication('Tint',1);

if strcmp('Tint',CmdName)
    if( CmdVal<10^-7)
        CmdVal=10^-7;
    end
    str=dec2hex(round(CmdVal/(25*10^-9)),6); %clock period=25 nS Result in seconds 
    %%%%operational test
    SrtData(1,:)='AA'; SrtData(2,:)='01';SrtData(3,:)='80';SrtData(4,:)='06';SrtData(5,:)='00';
    SrtData(6,:) =str(5:6);  % TintL
    SrtData(7,:) =str(3:4);  % Tint
    SrtData(8,:) =str(1:2);  % TintH,  Tint 1 mS = 013880H
    SrtData(9,:) ='00'; % Reserved
    SrtData(10,:)='00'; % Reserved
    SrtData(11,:)='00'; % Reserved
    


% elseif strcmp('FrameResolution',CmdName)
%     %%Frame Resolution  Time=(register value)*FRAME_RESOLUTION/70MHz
%     SrtData(1,:)='AA'; SrtData(2,:)='10';SrtData(3,:)='80';   SrtData(4,:)='02';SrtData(5,:)='00';
%     SrtData(6,:)='23'; SrtData(7,:)='00';  % Time's resolution equals 500 nanoseconds 23H=35D   ( 1.8143 microSeconds 7FH=127D )
%     
%     
    
    
elseif strcmp('PaternNum',CmdName)
    str=dec2hex(round(CmdVal),2);
    %%%%patern test
    SrtData(1,:) ='AA'; SrtData(2,:)='04';SrtData(3,:)='80';SrtData(4,:)='10';SrtData(5,:)='00';
    SrtData(6,:) = str;  %patern num
    
    
elseif strcmp('Read Parameters',CmdName)
    %%%%read
    SrtData(1,:) ='AA'; SrtData(2,:)='25';SrtData(3,:)='80';SrtData(4,:)='00';SrtData(5,:)='00';
    CmdVal = 'None'; 

elseif strcmp('PingTest',CmdName)
    %%ping test
    SrtData(1,:)='AA'; SrtData(2,:)='20';SrtData(3,:)='80';   SrtData(4,:)='00';SrtData(5,:)='00';



elseif strcmp('DetTemp',CmdName)
     SrtData(1,:)='AA'; SrtData(2,:)='21'; SrtData(3,:)='80'; SrtData(4,:)='00'; SrtData(5,:)='00'; 
     
     
    
    
 elseif strcmp('Operational',CmdName)
     if( CmdVal<10^-7)
        CmdVal=10^-7;
     end
     str=dec2hex(round(CmdVal/(25*10^-9)),6); %clock period=25 nS Result in seconds 
     
     SrtData(1,:)='AA'; SrtData(2,:)='02'; SrtData(3,:)='80'; SrtData(4,:)='15'; SrtData(5,:)='00'; %OPERATIONAL COMMAND DATA START
     SrtData(6,:) =str(5:6); SrtData(7,:) =str(3:4); SrtData(8,:)=str(1:2); % Integration time
     SrtData(9,:)='00'; SrtData(10,:)='00'; SrtData(11,:)='00';%Reserved
     SrtData(12,:)='00'; SrtData(13,:)='00'; %Vertical Offset  0
     SrtData(14,:)='00'; SrtData(15,:)='02'; %Vertical length  512
     SrtData(16,:)='80'; SrtData(17,:)='02'; %Horizontal length 640
     SrtData(18,:)='00'; SrtData(19,:)='00'; %Horizontal offset
     SrtData(20,:)='D2'; %Header disabled ,Photo diode bias 1 pA , pixel Gain HIGH    1    1010      010  one byte  previous 'D2'  "D0'
     SrtData(21,:)='80'; SrtData(22,:)='48'; SrtData(23,:)='28';% Frame time 66.00 mSec =2640000D clock's = 284880H
%      SrtData(21,:)='48'; SrtData(22,:)='58'; SrtData(23,:)='14';  % Frame time 33.33 mSec = 30 FPS
%      SrtData(21,:)='28'; SrtData(22,:)='2C'; SrtData(23,:)='0A';  % Frame time 16.67 mSec = 60 FPS
     SrtData(24,:)='84'; %Number of channels, Display mode, Master/Slave sync , Left/Right ,  Up/Doen   1  0000   1  0 0 one byte  84H
     SrtData(25,:)='01'; %Operational integration mode IwR
     SrtData(26,:)='42'; %FPP Power On, Reserved, Resolution 01    0000     10
%      SrtData(27,:)='E0';  SrtData(28,:)='A5'; SrtData(29,:)='01';% Frame Read Delay  = 54 mSec = 0.5micro*108000 
%      SrtData(30,:)='90'; SrtData(31,:)='01'; SrtData(32,:)='00';% Integration Delay   = 400*500nanosec=200 microsecond   ( C8   1.814285*200= 0.4 mSecond)

end







TrData = hex2dec(SrtData);
TrData = [TrData; checksum( TrData)];

% Flush any stale data before sending (drain completely)
pause(0.05);
while UutComHandle.BytesAvailable > 0
    fread(UutComHandle, UutComHandle.BytesAvailable);
    pause(0.05);
end

fwrite(UutComHandle,TrData,'async');
fprintf('Command: %s\nValue: %s\n', CmdName, CmdVal);
fprintf('hex: %s\n\n', reshape(dec2hex(TrData)', 1, []));

% Wait for response to start arriving
maxWait = 0.5;
waited = 0;
while UutComHandle.BytesAvailable == 0 && waited < maxWait
    pause(0.05);
    waited = waited + 0.05;
end
% Let full response arrive
pause(0.05);

if UutComHandle.BytesAvailable >0
    Rx=fread(UutComHandle,UutComHandle.BytesAvailable );
    Rx=dec2hex(Rx);
else
    Rx(1,:)='FF';
    Rx(2,:)='FF';
    Rx(3,:)='FF';
    Rx(4,:)='FF';
    Rx(5,:)='FF';
end