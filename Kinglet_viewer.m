close all
close('all', 'force')
clear all
clc    

object1 = imaqfind;
object2 = instrfind;
delete(object1);
delete(object2);

[VidObj, settings, connection, UutComHandle, ser, connection_flag] = connect;

B = 4360;
TzeroK = 273;
grab_path = 'C:\Users\alon.k\OneDrive - OPGAL OPTRONIC INDUSTRIES LTD\Documents\Opgal\MATLAB\Kinglet thermographic calibration\grab calibration data'   ;
    
offset_files = dir(fullfile('offset', '*.mat')); 
offset_file = offset_files(end);  % pick the newest file
offset_path = fullfile(offset_file.folder, offset_file.name);
offset_with_footer = load(offset_path);
offset = offset_with_footer.im_with_footer(1:end-1,:);

load('Rbb.mat', 'Rbb');
load('Rlens.mat', 'Rlens');
load('Err.mat', 'Err');
load('BadPixels.mat', 'BadPixels');

Tint = set_integration(VidObj, UutComHandle, 'AUTO_INTEGRATION');

points = [50, 50;                 % Top-left corner
          150, 150;          
          640-50, 50;              % Top-right corner
          640-150, 150;              
          640-50, 512-50;         % Bottom-right corner
          640-150, 512-150;         
          50, 512-50;             % Bottom-left corner
          150, 512-150;             
          640/2, 512/2]; % Center

fig = figure('Name', 'Thermal Image Viewer', 'Position', [100, 100, 800, 600], 'CloseRequestFcn', @(src, event) stopProgram(src, VidObj, UutComHandle, ser));

% Initialize NUC correction storage (empty means no correction applied)
setappdata(fig, 'thermometry_error', []);

% Add 1-point NUC button
btn_nuc = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', '1 Point NUC', ...
    'Position', [10, 10, 120, 30]);

% Add status text for NUC progress display
status_text = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', '', ...
    'Position', [140, 10, 300, 25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.2 0.4 0.8], ...
    'BackgroundColor', get(fig, 'Color'));

% Add measured FPS display
fps_display = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', 'Measured: -- FPS', ...
    'Position', [620, 10, 120, 25], ...
    'HorizontalAlignment', 'right', ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.2 0.2 0.6], ...
    'BackgroundColor', get(fig, 'Color'));
setappdata(fig, 'fps_display', fps_display);

% Add camera configured FPS display
camera_fps_display = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', 'Camera: -- FPS', ...
    'Position', [620, 35, 120, 25], ...
    'HorizontalAlignment', 'right', ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.1 0.5 0.1], ...
    'BackgroundColor', get(fig, 'Color'));
setappdata(fig, 'camera_fps_display', camera_fps_display);

% Add refresh camera FPS button
btn_refresh_fps = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', 'Refresh', ...
    'Position', [745, 35, 50, 25], ...
    'FontSize', 8, ...
    'Callback', @(~,~) updateCameraFPS(fig, UutComHandle));

% Read and display camera FPS at startup
updateCameraFPS(fig, UutComHandle);

% Initialize frame timing for FPS calculation
setappdata(fig, 'last_frame_time', tic);
setappdata(fig, 'fps_history', []);

% Set button callback with status_text handle
set(btn_nuc, 'Callback', @(src, event) performOnePointNUC(src, status_text, VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK));

% Create axes for image display
ax = axes('Parent', fig, 'Position', [0.05, 0.1, 0.9, 0.85]);
h_img = imshow(zeros(512, 640), [], 'Parent', ax);
hold(ax, 'on');

% Pre-create text objects for temperature points
h_texts = gobjects(size(points, 1), 1);
for i = 1:size(points, 1)
    h_texts(i) = text(ax, points(i, 1), points(i, 2), '', ...
        'Color', 'red', 'FontSize', 10, 'FontWeight', 'bold');
end

while ishandle(fig)    
    try
                % Calculate and display frame rate
        last_time = getappdata(fig, 'last_frame_time');
        elapsed = toc(last_time);
        setappdata(fig, 'last_frame_time', tic);
        
        % Smooth FPS using moving average (last 10 frames)
        fps_history = getappdata(fig, 'fps_history');
        if elapsed > 0
            current_fps = 1 / elapsed;
            fps_history = [fps_history, current_fps];
            if length(fps_history) > 10
                fps_history = fps_history(end-9:end);
            end
            setappdata(fig, 'fps_history', fps_history);
            avg_fps = mean(fps_history);
            
            fps_display = getappdata(fig, 'fps_display');
            set(fps_display, 'String', sprintf('Measured: %.1f FPS', avg_fps));
        end
        
        iTicks = Tint / (25e-9);
        im = getsnapshot(VidObj);
        im = double(im);    
%         Tfpa = read_fpa_temp(UutComHandle); % --->this line decreases fps
        for thermistor = 0:2
            fwrite(ser, thermistor, 'uint8');

            % Read the integer from the UART
            X = fread(ser, 4, 'uint8');
            little_intx = typecast(uint8(X), 'uint32');
            if thermistor == 0, Torange = num2str(little_intx); end
            if thermistor == 1, Tgreen = num2str(little_intx); end
            if thermistor == 2, Tyellow = num2str(little_intx); end
        end

        Tlens = str2double(Tgreen)/10000 + TzeroK; 
        b = Rlens./exp(B/Tlens);  
        NUC_Opix = b + Err;         

        % Per pix calculation
        Ud = (im - offset)/iTicks;         
        Therm_im = B./log(Rbb./(Ud - NUC_Opix)) - TzeroK;% .* (Ud > NUC_Opix);
        Therm_im = BPR_function_version_1(512,640,0 == BadPixels,Therm_im);
        
        % Apply 1-point NUC correction if available
        thermometry_error = getappdata(fig, 'thermometry_error');
        if ~isempty(thermometry_error) && size(thermometry_error, 1) == size(Therm_im, 1) && size(thermometry_error, 2) == size(Therm_im, 2)
            Therm_im = Therm_im - thermometry_error;
        end

        % Display Therm_im in a window
        set(h_img, 'CData', Therm_im);
        
        % Update color limits to auto-scale
        clim_min = min(Therm_im(:));
        clim_max = max(Therm_im(:));
        if clim_min < clim_max
            set(ax, 'CLim', [clim_min, clim_max]);
        end
        
        % Update text values (reuse existing objects)
        for i = 1:size(points, 1)
            x = points(i, 1);
            y = points(i, 2);
            set(h_texts(i), 'String', sprintf('%.2f', Therm_im(y, x)));
        end
        
        drawnow limitrate;
        
    catch ME
        % If it's just a communication hiccup, try to continue
       if contains(ME.message, 'Detector temperature read failed') || ...
          contains(ME.message, 'read failed')
           fprintf('Warning: %s - retrying...\n', ME.message);
           continue;  % Skip this iteration and try again
       end
       
       fprintf('Error: %s\n', ME.message);
       if ~isempty(ME.stack)
           fprintf('In: %s (line %d)\n', ME.stack(1).name, ME.stack(1).line);
       end
       error('Program terminated by user');
    end
end

function updateCameraFPS(fig, UutComHandle)
    % Read camera parameters and extract TFRAME to calculate configured FPS
    try
        camera_fps_display = getappdata(fig, 'camera_fps_display');
        set(camera_fps_display, 'String', 'Camera: reading...');
        drawnow;
        
        % Send Read Parameters command
        Rx = pelicanDcomunication(UutComHandle, 'Read Parameters', '');
        
        % Parse response to extract TFRAME
        % Response format: Header(1) + CmdID(2) + Length(2) + Data(21) + Checksum(1)
        % TFRAME is at data bytes 15-17, which are response bytes 21-23 (1-indexed)
        if size(Rx, 1) >= 23
            % Convert hex strings to decimal values
            tframe_low = hex2dec(Rx(21,:));    % Byte 15 of data (LSB)
            tframe_mid = hex2dec(Rx(22,:));    % Byte 16 of data
            tframe_high = hex2dec(Rx(23,:));   % Byte 17 of data (MSB)
            
            % Combine bytes to get TFRAME value (little-endian)
            tframe_ticks = tframe_low + tframe_mid * 256 + tframe_high * 65536;
            
            % Calculate frame period and FPS
            % Each tick = 25 ns (for 40 MHz FPP clock)
            frame_period_ms = tframe_ticks * 25e-9 * 1000;  % Convert to ms
            camera_fps = 1000 / frame_period_ms;  % Convert to FPS
            
            set(camera_fps_display, 'String', sprintf('Camera: %.1f FPS', camera_fps));
            fprintf('Camera configured FPS: %.2f (TFRAME=0x%06X, Period=%.2f ms)\n', ...
                camera_fps, tframe_ticks, frame_period_ms);
        else
            set(camera_fps_display, 'String', 'Camera: read error');
            fprintf('Camera FPS read failed: response too short (%d bytes)\n', size(Rx, 1));
        end
    catch ME
        camera_fps_display = getappdata(fig, 'camera_fps_display');
        set(camera_fps_display, 'String', 'Camera: error');
        fprintf('Error reading camera FPS: %s\n', ME.message);
    end
end

function stopProgram(fig, VidObj, UutComHandle, ser)
    % Close the figure window
    delete(fig);
    fclose(ser);
    delete(ser);
    
    % Close other resources
    if ~isempty(VidObj)
        stop(VidObj);
        delete(VidObj);
    end

    if ~isempty(UutComHandle)
        fclose(UutComHandle); 
        delete(UutComHandle);
    end

    object1 = imaqfind;
    object2 = instrfind;
    delete(object1);
    delete(object2);

    
    close all
    clear all
    clc
    fclose('all');
    error('Program terminated by user');
end

function performOnePointNUC(btn_handle, status_text, VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK)
    % Callback function for 1-point NUC button
    % This function performs the 1-point NUC calibration and stores the correction
    
    fig = ancestor(btn_handle, 'figure');
    
    % Disable button during calibration
    set(btn_handle, 'Enable', 'off');
    drawnow;
    
    try
        % Perform 1-point NUC calibration (status updates shown via status_text)
        [thermometry_error, median_temperature, ~] = collect_1point_nuc_radiometry(...
            VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, ...
            30, 3, B, TzeroK, status_text);
        
        if isempty(thermometry_error)
            % NUC failed - show message briefly, then continue
            set(status_text, 'String', 'NUC failed: Use uniform surface', 'ForegroundColor', [0.8 0.2 0.2]);
            set(btn_handle, 'Enable', 'on');
            
            % Clear the error message after 3 seconds
            t = timer('StartDelay', 3, 'TimerFcn', @(~,~) set(status_text, 'String', '', 'ForegroundColor', [0.2 0.4 0.8]));
            start(t);
            return;  % Don't store anything, keep previous state
        end

        % NUC succeeded - store and apply
        setappdata(fig, 'thermometry_error', thermometry_error);
        
        % Store the correction in figure appdata
        setappdata(fig, 'thermometry_error', thermometry_error);
        
        % Flush communication buffers to prevent issues when main loop resumes
        if ~isempty(UutComHandle)
            flushinput(UutComHandle);
            flushoutput(UutComHandle);
        end
        
        % Brief pause to let communication settle before main loop resumes
        pause(0.1);
        
        % Clear status and re-enable button
        set(status_text, 'String', '');
        set(btn_handle, 'Enable', 'on');
        
        fprintf('1-point NUC correction applied. Median temperature: %.2f ??C\n', median_temperature);
        
    catch ME
        % Re-enable button and clear status on error
        set(btn_handle, 'Enable', 'on');
        set(status_text, 'String', '');
        fprintf('Error during 1-point NUC calibration: %s\n', ME.message);
        rethrow(ME);
    end
end