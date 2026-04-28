classdef communicationTests

    methods    
        function test_settings(obj, settings)
            if (settings.DeviceID ~= 1) || ( settings. Timeout ~= 60 )
                error('Frame grabber has not been detected or correctly selected!');
            end
        end
    
        function test_COM(obj, connection)
            if (connection.InputBufferSize ~= 512) || (connection.BaudRate ~= 115200 )
                error('Communication port has not been detected or correctly selected!');
            end
        end
    
        function test_ping(obj, UutComHandle)
            Rx=pelicanDcomunication(UutComHandle ,'PingTest', 1);
            error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
            if strcmp(error_str,'FFFF')
                error('Ping test failed');
            end
        end
        
        function test_detector_temp(obj, UutComHandle)
            Rx=pelicanDcomunication(UutComHandle ,'DetTemp', 1);
            error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
            if strcmp(error_str,'FFFF')
                error('Detector temperature test failed');                
            end
        end
        
        function test_operational_Tint(obj, UutComHandle,Tint)
            Rx=pelicanDcomunication(UutComHandle ,'Operational', Tint);
            error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
            if strcmp(error_str,'FFFF')
                error('Detector exposure time test failed');
            end
        end
        
        function test_Tint(obj, UutComHandle, Tint)
            Rx=pelicanDcomunication(UutComHandle ,'Tint', Tint);
            error_str=[Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
            if strcmp(error_str,'FFFF')
                error('Detector integration time test failed');
            end
        end
    end
end
