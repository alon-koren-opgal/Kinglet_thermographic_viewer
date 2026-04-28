close all
close('all', 'force')
clear all
clc    

object1 = imaqfind;
object2 = instrfind;
delete(object1);
delete(object2);

[VidObj, settings, connection, UutComHandle, connection_flag] = connect;
ser = serial('COM3', 'BaudRate', 115200);  % open serial port
fopen(ser);

B = 4360;
TzeroK = 273;
grab_path = 'D:\Alon\Matlab shortcuts\Alon drafts\Kinglet thermographic viewer'   ;
    
offset_file = dir(fullfile('offset', '*.mat')); 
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

fig = figure('Name', 'Thermal Image Viewer', 'Position', [50, 50, 1200, 750], 'CloseRequestFcn', @(src, event) stopProgram(src, VidObj, UutComHandle, ser));

% Initialize NUC correction storage (empty means no correction applied)
setappdata(fig, 'thermometry_error', []);

% Initialize continuous auto integration state
setappdata(fig, 'continuous_auto_int_enabled', false);
setappdata(fig, 'frame_counter', 0);

% Initialize stored parameters structure with defaults
default_params = struct(...
    'threshold_value', 4500, ...
    'min_count', 10000, ...
    'max_count', 100000, ...
    'delta_init', 1.2e-7, ...
    'min_Tint', 1.2e-7, ...
    'max_Tint', 0.065, ...
    'K_max', 3.6, ...
    'frames_between', 30);
setappdata(fig, 'auto_int_params', default_params);
setappdata(fig, 'params_modified', false);

% ==================== CREATE AXES FOR IMAGE AND HISTOGRAM ====================
% Main thermal image axes
ax_image = axes('Parent', fig, 'Position', [0.22, 0.35, 0.55, 0.60]);
setappdata(fig, 'ax_image', ax_image);

% Histogram axes
ax_hist = axes('Parent', fig, 'Position', [0.22, 0.05, 0.55, 0.25]);
setappdata(fig, 'ax_hist', ax_hist);
title(ax_hist, 'Raw Pixel Histogram with Auto Integration Parameters');
xlabel(ax_hist, 'Pixel Value');
ylabel(ax_hist, 'Count');

% ==================== AUTO INTEGRATION PARAMETERS PANEL ====================
panel_auto_int = uipanel('Parent', fig, 'Title', 'Auto Integration Parameters', ...
    'Position', [0.01, 0.28, 0.18, 0.62], 'FontSize', 9);

% Parameter labels, defaults, tags and tooltips
param_labels = {'Threshold:', 'Min Count:', 'Max Count:', 'Delta Init:', ...
                'Min Tint (s):', 'Max Tint (s):', 'K Max:', 'Frames Between:'};
param_defaults = {'4500', '10000', '100000', '1.2e-7', '1.2e-7', '0.065', '3.6', '30'};
param_tags = {'threshold_value', 'min_count', 'max_count', 'delta_init', ...
              'min_Tint', 'max_Tint', 'K_max', 'frames_between'};
param_tooltips = {...
    'Pixel value threshold for saturation detection (typical: 4500-6500)', ...
    'Min pixels above threshold before increasing Tint (typical: 10000-40000)', ...
    'Max pixels above threshold before decreasing Tint (typical: 50000-100000)', ...
    'Initial step size for Tint adjustment in seconds (typical: 1.2e-7)', ...
    'Minimum allowed integration time in seconds (typical: 1.2e-7)', ...
    'Maximum allowed integration time in seconds (typical: 0.055-0.065)', ...
    'Maximum gain multiplier for Tint step scaling (typical: 3.6-4.5)', ...
    'Number of frames between auto integration updates in continuous mode'};

edit_handles = struct();
y_start = 0.92;
y_step = 0.088;

for i = 1:length(param_labels)
    y_pos = y_start - (i-1) * y_step;
    
    % Label with tooltip
    uicontrol('Parent', panel_auto_int, 'Style', 'text', ...
        'String', param_labels{i}, ...
        'Units', 'normalized', ...
        'Position', [0.02, y_pos, 0.50, 0.065], ...
        'HorizontalAlignment', 'left', ...
        'FontSize', 8, ...
        'TooltipString', param_tooltips{i});
    
    % Edit field with tooltip and callback for change detection
    edit_handles.(param_tags{i}) = uicontrol('Parent', panel_auto_int, 'Style', 'edit', ...
        'String', param_defaults{i}, ...
        'Units', 'normalized', ...
        'Position', [0.52, y_pos, 0.45, 0.070], ...
        'FontSize', 8, ...
        'Tag', param_tags{i}, ...
        'TooltipString', param_tooltips{i}, ...
        'Callback', @(src, event) onParamChanged(fig));
end

% Update Parameters button
btn_update_params = uicontrol('Parent', panel_auto_int, 'Style', 'pushbutton', ...
    'String', 'Update Parameters', ...
    'Units', 'normalized', ...
    'Position', [0.05, 0.01, 0.90, 0.07], ...
    'FontSize', 8, ...
    'BackgroundColor', [0.9 0.9 0.9], ...
    'TooltipString', 'Apply the current parameter values', ...
    'Callback', @(src, event) updateParameters(fig));
setappdata(fig, 'btn_update_params', btn_update_params);

% Parameters status indicator
params_status = uicontrol('Parent', panel_auto_int, 'Style', 'text', ...
    'String', 'Parameters: Applied', ...
    'Units', 'normalized', ...
    'Position', [0.02, 0.085, 0.96, 0.055], ...
    'HorizontalAlignment', 'center', ...
    'FontSize', 8, ...
    'ForegroundColor', [0.1 0.5 0.1], ...
    'FontWeight', 'bold');
setappdata(fig, 'params_status', params_status);

% Store edit handles in figure appdata
setappdata(fig, 'auto_int_edit_handles', edit_handles);

% ==================== STATUS PANEL ====================
panel_status = uipanel('Parent', fig, 'Title', 'Auto Integration Status', ...
    'Position', [0.01, 0.10, 0.18, 0.17], 'FontSize', 9);

% Current Tint display
uicontrol('Parent', panel_status, 'Style', 'text', ...
    'String', 'Current Tint:', ...
    'Units', 'normalized', ...
    'Position', [0.02, 0.68, 0.45, 0.25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 8);

status_tint_value = uicontrol('Parent', panel_status, 'Style', 'text', ...
    'String', sprintf('%.2f ms', Tint * 1000), ...
    'Units', 'normalized', ...
    'Position', [0.48, 0.68, 0.50, 0.25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 9, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.1 0.4 0.8]);
setappdata(fig, 'status_tint_value', status_tint_value);

% Pixels above threshold display
status_pixels = uicontrol('Parent', panel_status, 'Style', 'text', ...
    'String', 'N: --', ...
    'Units', 'normalized', ...
    'Position', [0.02, 0.38, 0.96, 0.25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 8, ...
    'ForegroundColor', [0.3 0.3 0.3]);
setappdata(fig, 'status_pixels', status_pixels);

% Status message display
status_auto_int = uicontrol('Parent', panel_status, 'Style', 'text', ...
    'String', 'Ready', ...
    'Units', 'normalized', ...
    'Position', [0.02, 0.08, 0.96, 0.25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 8, ...
    'ForegroundColor', [0.3 0.3 0.3]);
setappdata(fig, 'status_auto_int', status_auto_int);

% ==================== BUTTONS ====================
% Add 1-point NUC button
btn_nuc = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', '1 Point NUC', ...
    'Position', [10, 10, 100, 30], ...
    'TooltipString', 'Perform 1-point non-uniformity correction using a uniform temperature surface');

% Add Single Auto Integration button
btn_single_auto_int = uicontrol('Parent', fig, 'Style', 'pushbutton', ...
    'String', 'Auto Int', ...
    'Position', [10, 45, 100, 30], ...
    'TooltipString', 'Perform a single auto integration adjustment using current parameters', ...
    'Callback', @(src, event) performSingleAutoIntegration(fig, VidObj, UutComHandle, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK, ser));

% Add Continuous Auto Integration toggle button
btn_continuous_auto_int = uicontrol('Parent', fig, 'Style', 'togglebutton', ...
    'String', 'Cont. Auto Int', ...
    'Position', [115, 45, 100, 30], ...
    'Value', 0, ...
    'TooltipString', 'Toggle continuous auto integration (adjusts every N frames)', ...
    'Callback', @(src, event) toggleContinuousAutoIntegration(src, fig));

% Store button handle for access in main loop
setappdata(fig, 'btn_continuous_auto_int', btn_continuous_auto_int);

% Add status text for NUC progress display
status_text = uicontrol('Parent', fig, 'Style', 'text', ...
    'String', '', ...
    'Position', [115, 10, 200, 25], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.2 0.4 0.8], ...
    'BackgroundColor', get(fig, 'Color'));

% Set button callback with status_text handle
set(btn_nuc, 'Callback', @(src, event) performOnePointNUC(src, status_text, VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK));

% ==================== HISTOGRAM LEGEND PANEL ====================
panel_legend = uipanel('Parent', fig, 'Title', 'Histogram Legend', ...
    'Position', [0.80, 0.12, 0.19, 0.14], 'FontSize', 9);

uicontrol('Parent', panel_legend, 'Style', 'text', ...
    'String', '--- Threshold (red dashed)', ...
    'Units', 'normalized', ...
    'Position', [0.05, 0.65, 0.90, 0.30], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 8, ...
    'ForegroundColor', [0.8 0.1 0.1]);

uicontrol('Parent', panel_legend, 'Style', 'text', ...
    'String', 'Blue line: Raw pixel distribution', ...
    'Units', 'normalized', ...
    'Position', [0.05, 0.35, 0.90, 0.30], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 8, ...
    'ForegroundColor', [0.3 0.5 0.8]);

hist_N_display = uicontrol('Parent', panel_legend, 'Style', 'text', ...
    'String', '', ...
    'Units', 'normalized', ...
    'Position', [0.05, 0.05, 0.90, 0.30], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 8, ...
    'ForegroundColor', [0.1 0.1 0.8]);
setappdata(fig, 'hist_N_display', hist_N_display);

% ==================== FRAME RATE PANEL ====================
panel_fps = uipanel('Parent', fig, 'Title', 'Frame Rate', ...
    'Position', [0.80, 0.02, 0.19, 0.09], 'FontSize', 9);

fps_display = uicontrol('Parent', panel_fps, 'Style', 'text', ...
    'String', 'FPS: --', ...
    'Units', 'normalized', ...
    'Position', [0.05, 0.15, 0.90, 0.70], ...
    'HorizontalAlignment', 'left', ...
    'FontSize', 10, ...
    'FontWeight', 'bold', ...
    'ForegroundColor', [0.2 0.2 0.6]);
setappdata(fig, 'fps_display', fps_display);

% Initialize frame timing
setappdata(fig, 'last_frame_time', tic);
setappdata(fig, 'fps_history', []);

% Create image object once
h_img = imshow(zeros(512, 640), [], 'Parent', ax_image);
hold(ax_image, 'on');

% Pre-create text objects for temperature points
h_texts = gobjects(size(points, 1), 1);
for i = 1:size(points, 1)
    h_texts(i) = text(ax_image, points(i, 1), points(i, 2), '', ...
        'Color', 'red', 'FontSize', 10, 'FontWeight', 'bold');
end
setappdata(fig, 'h_img', h_img);
setappdata(fig, 'h_texts', h_texts);

% Initialize histogram with stairs instead of bars
ax_hist = getappdata(fig, 'ax_hist');
hold(ax_hist, 'on');
h_hist_line = stairs(ax_hist, 1:100, zeros(1,100), 'Color', [0.3 0.5 0.8], 'LineWidth', 1.5);
h_thresh_line = plot(ax_hist, [4500 4500], [0 1], 'r--', 'LineWidth', 2);
h_N_text = text(ax_hist, 0, 0, '', 'FontSize', 12, 'FontWeight', 'bold', 'BackgroundColor', [1 1 1 0.7]);
grid(ax_hist, 'on');
xlabel(ax_hist, 'Raw Pixel Value');
ylabel(ax_hist, 'Pixel Count');

setappdata(fig, 'h_hist_line', h_hist_line);
setappdata(fig, 'h_thresh_line', h_thresh_line);
setappdata(fig, 'h_N_text', h_N_text);

while ishandle(fig)    
    try
        % Calculate and display frame rate
        last_time = getappdata(fig, 'last_frame_time');
        elapsed = toc(last_time);
        setappdata(fig, 'last_frame_time', tic);
        
        % Smooth FPS using moving average
        fps_history = getappdata(fig, 'fps_history');
        current_fps = 1 / elapsed;
        fps_history = [fps_history, current_fps];
        if length(fps_history) > 10
            fps_history = fps_history(end-9:end);  % Keep last 10 samples
        end
        setappdata(fig, 'fps_history', fps_history);
        avg_fps = mean(fps_history);
        
        fps_display = getappdata(fig, 'fps_display');
        set(fps_display, 'String', sprintf('FPS: %.1f', avg_fps));

        % Check for continuous auto integration
        if getappdata(fig, 'continuous_auto_int_enabled')
            frame_counter = getappdata(fig, 'frame_counter') + 1;
            setappdata(fig, 'frame_counter', frame_counter);
            
            % Get frames_between from stored parameters
            params = getappdata(fig, 'auto_int_params');
            frames_between = params.frames_between;
            
            % Update status with frame count
            status_auto_int = getappdata(fig, 'status_auto_int');
            set(status_auto_int, 'String', sprintf('Cont: %d/%d', frame_counter, frames_between), ...
                'ForegroundColor', [0.1 0.5 0.1]);
            
            if frame_counter >= frames_between
                % Update status to show auto int in progress
                set(status_auto_int, 'String', 'Adjusting...', 'ForegroundColor', [0.8 0.5 0.1]);
                drawnow;
                
                % Perform auto integration with live display
                Tint = performAutoIntegrationWithParams(fig, VidObj, UutComHandle, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK, ser, true);
                setappdata(fig, 'frame_counter', 0);
                
                % Update Tint display
                status_tint_value = getappdata(fig, 'status_tint_value');
                set(status_tint_value, 'String', sprintf('%.2f ms', Tint * 1000));
            end
        end
        
        iTicks = Tint / (25e-9);
        im = getsnapshot(VidObj);
        im_raw = im;  % Keep raw image for histogram
        im = double(im);    
        % Tfpa = read_fpa_temp(UutComHandle);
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

                % Update thermal image (don't recreate)
        h_img = getappdata(fig, 'h_img');
        h_texts = getappdata(fig, 'h_texts');
        
        set(h_img, 'CData', Therm_im);
        clim_min = min(Therm_im(:));
        clim_max = max(Therm_im(:));
        if clim_min < clim_max
            set(ax_image, 'CLim', [clim_min, clim_max]);
        end
        
        % Update text values (reuse existing objects)
        for i = 1:size(points, 1)
            x = points(i, 1);
            y = points(i, 2);
            set(h_texts(i), 'String', sprintf('%.2f', Therm_im(y, x)));
        end
        
        % % Update histogram with current parameters
        params = getappdata(fig, 'auto_int_params');
        updateHistogram(fig, double(im_raw), params);
        
        drawnow;
        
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

function updateHistogram(fig, im_raw, params)
    h_hist_line = getappdata(fig, 'h_hist_line');
    h_thresh_line = getappdata(fig, 'h_thresh_line');
    h_N_text = getappdata(fig, 'h_N_text');
    hist_N_display = getappdata(fig, 'hist_N_display');
    status_pixels = getappdata(fig, 'status_pixels');
    ax_hist = getappdata(fig, 'ax_hist');
    
    threshold = params.threshold_value;
    min_count = params.min_count;
    max_count = params.max_count;
    
    % Calculate histogram
    im_vec = im_raw(:);
    [counts, edges] = histcounts(im_vec, 100);
    bin_centers = (edges(1:end-1) + edges(2:end)) / 2;
    
    N = sum(im_vec > threshold);
    
    % Update stairs line
    set(h_hist_line, 'XData', bin_centers, 'YData', counts);
    
    % Calculate y_max FIRST
    y_max = max(counts) * 1.1;
    if y_max == 0, y_max = 1; end
    
    % Now update threshold line (AFTER y_max is calculated)
    set(h_thresh_line, 'XData', [threshold threshold], 'YData', [0 y_max]);
    
    % Update axes limits
    x_min = min(im_vec);
    x_max = max(im_vec);
    if x_max <= x_min, x_max = x_min + 1; end
    xlim(ax_hist, [x_min x_max]);
    ylim(ax_hist, [0 y_max]);
    
    % Update N display
    if N < min_count
        n_color = [0.1 0.6 0.1];
    elseif N > max_count
        n_color = [0.9 0.3 0.1];
    else
        n_color = [0.1 0.4 0.8];
    end
    
    set(h_N_text, 'Position', [x_max*0.7, y_max*0.85, 0], ...
        'String', sprintf('N = %d', N), 'Color', n_color);
    set(hist_N_display, 'String', sprintf('N = %d', N), 'ForegroundColor', n_color);
    set(status_pixels, 'String', sprintf('N=%d', N), 'ForegroundColor', n_color);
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

function onParamChanged(fig)
    % Called when any parameter edit field is changed
    setappdata(fig, 'params_modified', true);
    
    % Update visual indication
    params_status = getappdata(fig, 'params_status');
    btn_update_params = getappdata(fig, 'btn_update_params');
    
    set(params_status, 'String', 'Parameters: MODIFIED', 'ForegroundColor', [0.8 0.4 0.1]);
    set(btn_update_params, 'BackgroundColor', [1.0 0.8 0.6], 'FontWeight', 'bold');
end

function updateParameters(fig)
    % Read all parameter values from UI and store them
    edit_handles = getappdata(fig, 'auto_int_edit_handles');
    
    params = struct();
    params.threshold_value = str2double(get(edit_handles.threshold_value, 'String'));
    params.min_count = str2double(get(edit_handles.min_count, 'String'));
    params.max_count = str2double(get(edit_handles.max_count, 'String'));
    params.delta_init = str2double(get(edit_handles.delta_init, 'String'));
    params.min_Tint = str2double(get(edit_handles.min_Tint, 'String'));
    params.max_Tint = str2double(get(edit_handles.max_Tint, 'String'));
    params.K_max = str2double(get(edit_handles.K_max, 'String'));
    params.frames_between = str2double(get(edit_handles.frames_between, 'String'));
    
    % Store parameters
    setappdata(fig, 'auto_int_params', params);
    setappdata(fig, 'params_modified', false);
    
    % Update visual indication
    params_status = getappdata(fig, 'params_status');
    btn_update_params = getappdata(fig, 'btn_update_params');
    
    set(params_status, 'String', 'Parameters: Applied', 'ForegroundColor', [0.1 0.5 0.1]);
    set(btn_update_params, 'BackgroundColor', [0.7 0.9 0.7], 'FontWeight', 'normal');
    
    % Flash green briefly then return to normal
    pause(0.3);
    set(btn_update_params, 'BackgroundColor', [0.9 0.9 0.9]);
    
    fprintf('Parameters updated:\n');
    fprintf('  Threshold: %.0f, Min Count: %.0f, Max Count: %.0f\n', params.threshold_value, params.min_count, params.max_count);
    fprintf('  Delta Init: %.2e, Min Tint: %.2e, Max Tint: %.4f\n', params.delta_init, params.min_Tint, params.max_Tint);
    fprintf('  K Max: %.2f, Frames Between: %.0f\n', params.K_max, params.frames_between);
end

function performOnePointNUC(btn_handle, status_text, VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK)
    % Callback function for 1-point NUC button
    fig = ancestor(btn_handle, 'figure');
    
    set(btn_handle, 'Enable', 'off');
    drawnow;
    
    try
        [thermometry_error, median_temperature, ~] = collect_1point_nuc_radiometry(...
            VidObj, UutComHandle, ser, offset, Rbb, Rlens, Err, BadPixels, ...
            30, 3, B, TzeroK, status_text);
        
        if isempty(thermometry_error)
            set(status_text, 'String', 'NUC failed: Use uniform surface', 'ForegroundColor', [0.8 0.2 0.2]);
            set(btn_handle, 'Enable', 'on');
            t = timer('StartDelay', 3, 'TimerFcn', @(~,~) set(status_text, 'String', '', 'ForegroundColor', [0.2 0.4 0.8]));
            start(t);
            return;
        end

        setappdata(fig, 'thermometry_error', thermometry_error);
        
        if ~isempty(UutComHandle)
            flushinput(UutComHandle);
            flushoutput(UutComHandle);
        end
        
        pause(0.1);
        set(status_text, 'String', '');
        set(btn_handle, 'Enable', 'on');
        fprintf('1-point NUC correction applied. Median temperature: %.2f C\n', median_temperature);
        
    catch ME
        set(btn_handle, 'Enable', 'on');
        set(status_text, 'String', '');
        fprintf('Error during 1-point NUC calibration: %s\n', ME.message);
        rethrow(ME);
    end
end

function performSingleAutoIntegration(fig, VidObj, UutComHandle, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK, ser)
    % Callback function for single auto integration button
    status_auto_int = getappdata(fig, 'status_auto_int');
    status_tint_value = getappdata(fig, 'status_tint_value');
    
    if getappdata(fig, 'params_modified')
        updateParameters(fig);
    end
    
    set(status_auto_int, 'String', 'Adjusting Tint...', 'ForegroundColor', [0.8 0.5 0.1]);
    drawnow;
    
    try
        Tint = performAutoIntegrationWithParams(fig, VidObj, UutComHandle, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK, ser, true);
        
        set(status_tint_value, 'String', sprintf('%.2f ms', Tint * 1000));
        set(status_auto_int, 'String', 'Auto int complete', 'ForegroundColor', [0.1 0.5 0.1]);
        
        assignin('base', 'Tint', Tint);
        fprintf('Auto integration complete. Tint: %.4f s (%.2f ms)\n', Tint, Tint * 1000);
    catch ME
        set(status_auto_int, 'String', 'Auto int failed!', 'ForegroundColor', [0.8 0.2 0.2]);
        fprintf('Error during auto integration: %s\n', ME.message);
    end
end

function toggleContinuousAutoIntegration(btn_handle, fig)
    is_enabled = get(btn_handle, 'Value');
    setappdata(fig, 'continuous_auto_int_enabled', is_enabled);
    setappdata(fig, 'frame_counter', 0);
    
    status_auto_int = getappdata(fig, 'status_auto_int');
    
    if is_enabled && getappdata(fig, 'params_modified')
        updateParameters(fig);
    end
    
    if is_enabled
        set(btn_handle, 'BackgroundColor', [0.7 0.9 0.7]);
        set(status_auto_int, 'String', 'Continuous: ON', 'ForegroundColor', [0.1 0.5 0.1]);
        fprintf('Continuous auto integration enabled.\n');
    else
        set(btn_handle, 'BackgroundColor', get(0, 'defaultUicontrolBackgroundColor'));
        set(status_auto_int, 'String', 'Continuous: OFF', 'ForegroundColor', [0.5 0.5 0.5]);
        fprintf('Continuous auto integration disabled.\n');
    end
end

function Tint = performAutoIntegrationWithParams(fig, VidObj, UutComHandle, offset, Rbb, Rlens, Err, BadPixels, B, TzeroK, ser, show_live)
    % Performs auto integration using stored parameters with live display
    
    params = getappdata(fig, 'auto_int_params');
    status_auto_int = getappdata(fig, 'status_auto_int');
    status_tint_value = getappdata(fig, 'status_tint_value');
    status_pixels = getappdata(fig, 'status_pixels');
    ax_image = getappdata(fig, 'ax_image');
    
    threshold_value = params.threshold_value;
    min_count = params.min_count;
    max_count = params.max_count;
    delta_init = params.delta_init;
    min_Tint = params.min_Tint;
    max_Tint = params.max_Tint;
    K_max = params.K_max;
    
    average_count = (min_count + max_count) / 2;
    previous_delta = 0;
    delta = 0;
    iteration = 0;
    
    im = getsnapshot(VidObj);
    
    while true
        iteration = iteration + 1;
        im = double(im);
        current_Tint = set_integration(VidObj, UutComHandle, 'GET_INTEGRATION');
        im_max = max(im(:));
        delta_max = 0.1 * current_Tint;
        
        pixels_above_threshold = (im > threshold_value);
        N = sum(pixels_above_threshold(:));
        
        % Update status displays
        set(status_auto_int, 'String', sprintf('Iter %d', iteration), 'ForegroundColor', [0.8 0.5 0.1]);
        set(status_pixels, 'String', sprintf('N=%d (range: %d-%d)', N, min_count, max_count));
        set(status_tint_value, 'String', sprintf('%.2f ms', current_Tint * 1000));
        
        % Update histogram during auto integration
        updateHistogram(fig, im, params);
        
        % Show live thermal image if requested
        if show_live
            iTicks = current_Tint / (25e-9);
            
            for thermistor = 0:2
                fwrite(ser, thermistor, 'uint8');
                X = fread(ser, 4, 'uint8');
                little_intx = typecast(uint8(X), 'uint32');
                if thermistor == 1, Tgreen = num2str(little_intx); end
            end
            
            Tlens = str2double(Tgreen)/10000 + 273;
            b = Rlens./exp(B/Tlens);
            NUC_Opix = b + Err;
            
            Ud = (im - offset)/iTicks;
            Therm_im = B./log(Rbb./(Ud - NUC_Opix)) - 273;
            Therm_im = BPR_function_version_1(512, 640, 0 == BadPixels, Therm_im);
            
            thermometry_error = getappdata(fig, 'thermometry_error');
            if ~isempty(thermometry_error) && all(size(thermometry_error) == size(Therm_im))
                Therm_im = Therm_im - thermometry_error;
            end
            
            h_img = getappdata(fig, 'h_img');
            set(h_img, 'CData', Therm_im);
            clim_min = min(Therm_im(:));
            clim_max = max(Therm_im(:));
            if clim_min < clim_max
                set(ax_image, 'CLim', [clim_min, clim_max]);
            end
            title(ax_image, sprintf('Auto Int - Iter %d | Tint: %.2f ms | N: %d', iteration, current_Tint * 1000, N), 'FontSize', 11);
        end
        drawnow;
        
        if im_max == 0
            error('Error: Blank image');
        end
        
        if N == 0
            if current_Tint < max_Tint
                if previous_delta > 0
                    delta = min(K_max * previous_delta, delta_max);
                    Tint = min(current_Tint + delta, max_Tint);
                else
                    delta = min(K_max * delta_init, delta_max);
                    Tint = min(current_Tint + delta, max_Tint);
                end
            else
                Tint = max_Tint;
                break
            end
            
        elseif N <= min_count
            if current_Tint < max_Tint
                if previous_delta > 0
                    K = min(average_count / N, K_max);
                    delta = min(K * previous_delta, delta_max);
                    Tint = min(current_Tint + delta, max_Tint);
                else
                    delta = delta_init;
                    Tint = min(current_Tint + delta, max_Tint);
                end
            else
                Tint = min(current_Tint, max_Tint);
                break
            end
            
        elseif N <= max_count
            Tint = min(current_Tint, max_Tint);
            break
            
        elseif N > max_count
            if current_Tint >= min_Tint
                if previous_delta < 0
                    K = min(N / average_count, K_max);
                    delta = max(K * previous_delta, -delta_max);
                    Tint = max(current_Tint + delta, min_Tint);
                else
                    delta = max(-delta_init, -delta_max);
                    Tint = max(current_Tint + delta, min_Tint);
                end
            else
                Tint = min_Tint;
                break;
            end
        end
        
        Rx = pelicanDcomunication(UutComHandle, 'Tint', Tint);
        error_str = [Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
        if strcmp(error_str, 'FFFF')
            Rx = pelicanDcomunication(UutComHandle, 'Operational', Tint);
            error_str = [Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
            if strcmp(error_str, 'FFFF')
                error('Detector integration time set failed');
            end
        end
        
        set(status_tint_value, 'String', sprintf('%.2f ms', Tint * 1000));
        drawnow;
        
        for i = 1:4
            im = getsnapshot(VidObj);
        end
        previous_delta = delta;
    end
    
    Rx = pelicanDcomunication(UutComHandle, 'Tint', Tint);
    error_str = [Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
    if strcmp(error_str, 'FFFF')
        Rx = pelicanDcomunication(UutComHandle, 'Operational', Tint);
        error_str = [Rx(2,1) Rx(2,2) Rx(3,1) Rx(3,2)];
        if strcmp(error_str, 'FFFF')
            error('Detector integration time set failed');
        end
    end
    
    set(status_tint_value, 'String', sprintf('%.2f ms', Tint * 1000));
    set(status_pixels, 'String', sprintf('N=%d (converged)', N));
    title(ax_image, '');
    
    assignin('base', 'Tint', Tint);
end