function Tint_reading = set_integration(VidObj, UutComHandle, command)

if startsWith(command, 'GET_INTEGRATION')
    Rx=pelicanDcomunication(UutComHandle ,'Read Parameters','');
    error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
    if strcmp(error_str,'FFFF')
        error('Detector integration time read failed');
    end
    Tint_reading = hex2dec([Rx(8, :), Rx(7, :), Rx(6, :)]) * (25e-9);
end

if startsWith(command, 'MANUAL_INTEGRATION')
    % Extract Tint parameter
    commandParts = strsplit(command, ',');
    Tint = str2double(commandParts{2});
    
    Rx=pelicanDcomunication(UutComHandle ,'Tint',Tint);
    error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
    if strcmp(error_str,'FFFF')
        Rx=pelicanDcomunication(UutComHandle ,'Operational', Tint);
        error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
        if strcmp(error_str,'FFFF')
            error('Detector integration time set failed');
        end
    end
    Rx=pelicanDcomunication(UutComHandle ,'Read Parameters','');
    Tint_reading = hex2dec([Rx(8, :), Rx(7, :), Rx(6, :)]) * (25e-9);
end

if startsWith(command, 'AUTO_INTEGRATION')
    set_auto_integration_time(VidObj, UutComHandle);
    Rx=pelicanDcomunication(UutComHandle ,'Read Parameters','');
    error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
    if strcmp(error_str,'FFFF')
        error('Detector integration time read failed');
    end
    Tint_reading = hex2dec([Rx(8, :), Rx(7, :), Rx(6, :)]) * (25e-9);
end
end