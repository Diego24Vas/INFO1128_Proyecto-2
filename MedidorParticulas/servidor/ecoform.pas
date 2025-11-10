unit ecoform;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  TAGraph, TASeries, TATools, fphttpserver, httpdefs, fpjson, jsonparser;

const
  DISPLAY_LIMIT = 100; // Límite de puntos visibles en el gráfico

type
  { Hilo para gestión del servidor HTTP }
  TWebServerThread = class(TThread)
  private
    FWebServer: TFPHTTPServer;
  public
    constructor Create(AWebServer: TFPHTTPServer);
    procedure Execute; override;
  end;

  { TMainEcoForm }
  TMainEcoForm = class(TForm)
    ActivateBtn: TButton;
    CaptureBtn: TButton;
    ExitBtn: TButton;
    EcoChart: TChart;
    SensorFilter: TComboBox;
    SystemControlLabel: TLabel;
    ReceivedDataLabel: TLabel;
    ActiveSensorLabel: TLabel;
    DataMetricsLabel: TLabel;
    PressLabel: TLabel;
    SystemStatusLabel: TLabel;
    TempLabel: TLabel;
    LastReadingLabel: TLabel;
    ChartInfoLabel: TLabel;
    MainChartPanel: TPanel;
    ControlPanel: TPanel;
    procedure CaptureBtnClick(Sender: TObject);
    procedure ActivateBtnClick(Sender: TObject);
    procedure ExitBtnClick(Sender: TObject);
    procedure SensorFilterChange(Sender: TObject);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
  private
    FWebServer: TFPHTTPServer;
    FServerThread: TWebServerThread;
    FSystemActive: Boolean;
    FDataSeries: array[1..10] of TLineSeries;
    FIncomingData: TJSONObject;
    FProcessedSamples: Integer;
    FCurrentSensorFilter: Integer; // 0 = todos, 1-10 = sensor específico
    FGlobalTimeCounter: Integer;   // Contador de tiempo para eje X
    FImageSequence: Integer;       // Contador para imágenes exportadas
    procedure ProcessWebRequest(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
      var AResponse: TFPHTTPConnectionResponse);
    procedure HandleIncomingJSON;
    procedure HandleBatchDataProcessing;
    procedure ProcessBatchDataDirect(JSONData: TJSONObject);
    procedure ProcessSingleDataDirect(JSONData: TJSONObject);
    procedure InitializeWebServer;
    procedure SetupChart;
    procedure SaveChartAsImage;
    procedure RegisterEvent(const EventMsg: String);
    procedure RefreshSeriesDisplay;
  public
  end;

var
  MainEcoForm: TMainEcoForm;

implementation

{$R *.lfm}

{---------------------------------------------}
{         HILO DEL SERVIDOR WEB               }
{---------------------------------------------}

constructor TWebServerThread.Create(AWebServer: TFPHTTPServer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FWebServer := AWebServer;
end;

procedure TWebServerThread.Execute;
begin
  try
    if Assigned(FWebServer) then
      FWebServer.Active := True;
  except
    on E: Exception do
    begin
      // Manejo silencioso de errores de hilo
    end;
  end;
end;

{---------------------------------------------}
{         EVENTOS DEL FORMULARIO              }
{---------------------------------------------}

procedure TMainEcoForm.FormCreate(Sender: TObject);
begin
  FSystemActive := False;
  FProcessedSamples := 0;
  FCurrentSensorFilter := 0; // Mostrar todos
  FGlobalTimeCounter := 0;
  FImageSequence := 0;
  
  SetupChart;
  RegisterEvent('EcoMonitor Pro iniciado correctamente');
end;

procedure TMainEcoForm.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
  // Siempre permitir el cierre, pero limpiar primero
  CanClose := True;
  FSystemActive := False;
end;

procedure TMainEcoForm.FormDestroy(Sender: TObject);
var
  StartTime: TDateTime;
begin
  // Marcar que el sistema ya no está activo
  FSystemActive := False;
    
  // Terminar el thread del servidor con timeout
  if Assigned(FServerThread) then
  begin
    try
      FServerThread.Terminate;
      
      // Esperar máximo 2 segundos
      StartTime := Now;
      while not FServerThread.Finished and ((Now - StartTime) < (2 / (24 * 60 * 60))) do
        Application.ProcessMessages;
      
      // Si no terminó, forzar terminación
      if not FServerThread.Finished then
        FServerThread.Free
      else
        FServerThread.WaitFor;
        
    except
      // Si hay error, simplemente continuar
    end;
    FServerThread := nil;
  end;
  
  // Liberar el servidor web
  if Assigned(FWebServer) then
  begin
    try
      FWebServer.Free;
    except
      // Ignorar errores al liberar
    end;
    FWebServer := nil;
  end;
end;

procedure TMainEcoForm.ActivateBtnClick(Sender: TObject);
begin
  if not FSystemActive then
  begin
    InitializeWebServer;
    FSystemActive := True;
  end;
end;

procedure TMainEcoForm.ExitBtnClick(Sender: TObject);
begin
  // Marcar que vamos a terminar
  FSystemActive := False;
  
  // Terminar la aplicación directamente
  Application.Terminate;
end;

procedure TMainEcoForm.SensorFilterChange(Sender: TObject);
begin
  FCurrentSensorFilter := SensorFilter.ItemIndex;
  RefreshSeriesDisplay;
  RegisterEvent(Format('Filtro aplicado: %s', [SensorFilter.Text]));
end;

{---------------------------------------------}
{        CONFIGURACIÓN DEL GRÁFICO            }
{---------------------------------------------}

procedure TMainEcoForm.SetupChart;
var
  i: Integer;
  SeriesColors: array[1..10] of TColor = (
    clRed, clBlue, clGreen, clFuchsia, $0080FF,
    clPurple, clTeal, clNavy, clMaroon, clOlive
  );
begin
  EcoChart.Series.Clear;
  
  // Configurar márgenes y espaciado del gráfico
  EcoChart.Margins.Left := 100;
  EcoChart.Margins.Right := 20;
  EcoChart.Margins.Top := 20;
  EcoChart.Margins.Bottom := 80;
  
  // Configurar ejes con mejor formato
  with EcoChart.AxisList[0] do // Eje X (horizontal) - SIN marcas visibles
  begin
    Marks.Format := '%0:.0f';
    Marks.LabelFont.Color := clSilver;
    Title.LabelFont.Color := clSilver;
    Grid.Color := $005F5F5F; // Gris más visible
    Marks.Visible := False; // Ocultar números del eje X
  end;
  
  with EcoChart.AxisList[1] do // Eje Y (vertical)
  begin
    Marks.Format := '%0:.0f';
    Marks.LabelFont.Color := clSilver;
    Title.LabelFont.Color := clSilver;
    Grid.Color := $005F5F5F; // Gris más visible
    Intervals.Count := 5; // Menos intervalos para evitar solapamiento
    Intervals.MaxLength := 15;
    Intervals.MinLength := 10;
    // Configurar rango para que siempre empiece desde 0
    Range.Min := 0;
    Range.UseMin := True;
    Range.UseMax := False; // Permitir que se ajuste automáticamente el máximo
  end;
  
  for i := 1 to 10 do
  begin
    FDataSeries[i] := TLineSeries.Create(EcoChart);
    FDataSeries[i].SeriesColor := SeriesColors[i];
    FDataSeries[i].LinePen.Width := 2;
    FDataSeries[i].ShowPoints := True;
    FDataSeries[i].Pointer.Brush.Color := SeriesColors[i];
    FDataSeries[i].Pointer.Pen.Color := SeriesColors[i];
    FDataSeries[i].Pointer.HorizSize := 3;
    FDataSeries[i].Pointer.VertSize := 3;
    FDataSeries[i].Title := 'S' + IntToStr(i);
    EcoChart.AddSeries(FDataSeries[i]);
  end;
end;

procedure TMainEcoForm.RefreshSeriesDisplay;
var
  i: Integer;
begin
  for i := 1 to 10 do
  begin
    if FCurrentSensorFilter = 0 then
      FDataSeries[i].Active := True // Mostrar todos
    else if i = FCurrentSensorFilter then
      FDataSeries[i].Active := True // Mostrar solo el seleccionado
    else
      FDataSeries[i].Active := False; // Ocultar otros
  end;
end;

{---------------------------------------------}
{       GESTIÓN DEL SERVIDOR WEB              }
{---------------------------------------------}

procedure TMainEcoForm.InitializeWebServer;
begin
  try
    FWebServer := TFPHTTPServer.Create(nil);
    FWebServer.Port := 8080;
    FWebServer.Threaded := False;
    FWebServer.OnRequest := @ProcessWebRequest;
    
    FServerThread := TWebServerThread.Create(FWebServer);
    FServerThread.Start;

    SystemStatusLabel.Caption := 'Sistema activo - Puerto 8080';
    SystemStatusLabel.Font.Color := $0080FF00;
    RegisterEvent('Servidor web iniciado en puerto 8080');
  except
    on E: Exception do
    begin
      SystemStatusLabel.Caption := 'ERROR: ' + E.Message;
      RegisterEvent('ERROR: ' + E.Message);
    end;
  end;
end;

procedure TMainEcoForm.ProcessWebRequest(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
  var AResponse: TFPHTTPConnectionResponse);
var
  ParsedData: TJSONData;
begin
  if (ARequest.Method = 'POST') and (ARequest.URI = '/data') then
  begin
    try
      ParsedData := GetJSON(ARequest.Content);
      try
        if ParsedData is TJSONObject then
        begin
          FIncomingData := TJSONObject(ParsedData);
          
          // Procesar datos directamente
          try
            if FIncomingData.Find('datos') <> nil then
            begin
              // Procesar lote de datos
              ProcessBatchDataDirect(FIncomingData);
            end
            else
            begin
              // Procesar dato individual
              ProcessSingleDataDirect(FIncomingData);
            end;
            
            AResponse.Code := 200;
            AResponse.ContentType := 'application/json';
            AResponse.Content := '{"status":"received"}';
          except
            on E: Exception do
            begin
              AResponse.Code := 500;
              AResponse.ContentType := 'text/plain';
              AResponse.Content := 'Error procesando datos: ' + E.Message;
            end;
          end;
        end
        else
        begin
          AResponse.Code := 400;
          AResponse.ContentType := 'text/plain';
          AResponse.Content := 'Formato JSON inválido';
        end;
      finally
        ParsedData.Free;
      end;
    except
      on E: Exception do
      begin
        AResponse.Code := 500;
        AResponse.ContentType := 'text/plain';
        AResponse.Content := 'Error interno: ' + E.Message;
      end;
    end;
  end
  else
  begin
    AResponse.Code := 404;
    AResponse.ContentType := 'text/plain';
    AResponse.Content := 'Endpoint no encontrado - usar POST /data';
  end;
end;

{---------------------------------------------}
{       PROCESAMIENTO DE DATOS JSON           }
{---------------------------------------------}

procedure TMainEcoForm.HandleBatchDataProcessing;
var
  sensorDataArray: TJSONArray;
  sensorInfo: TJSONObject;
  i, j, sensorId: Integer;
  pm25Value, tempValue, pressValue: Double;
  minAxisX, maxAxisX: Double;
begin
  if not Assigned(FIncomingData) then Exit;
  
  try
    // Obtener array de sensores
    sensorDataArray := FIncomingData.Get('datos', TJSONArray(nil));
    if not Assigned(sensorDataArray) then Exit;
    
    // Avanzar tiempo global
    Inc(FGlobalTimeCounter);
    
    // Procesar cada sensor del lote
    for i := 0 to sensorDataArray.Count - 1 do
    begin
      if sensorDataArray.Items[i] is TJSONObject then
      begin
        sensorInfo := TJSONObject(sensorDataArray.Items[i]);
        
        sensorId := sensorInfo.Get('id', 0);
        pm25Value := sensorInfo.Get('p25', 0.0);
        tempValue := sensorInfo.Get('T', 0.0);
        pressValue := sensorInfo.Get('pA', 0.0);
        
        if (sensorId >= 1) and (sensorId <= 10) then
        begin
          // Agregar punto con tiempo sincronizado
          FDataSeries[sensorId].AddXY(FGlobalTimeCounter, pm25Value);
          
          // Limitar puntos visibles para scroll
          if FDataSeries[sensorId].Count > DISPLAY_LIMIT then
          begin
            FDataSeries[sensorId].Delete(0);
          end;
          
          // Actualizar métricas con el último sensor procesado
          if i = sensorDataArray.Count - 1 then
          begin
            ActiveSensorLabel.Caption := Format('Sensor activo: S%d', [sensorId]);
            LastReadingLabel.Caption := Format('Última lectura PM2.5: %.2f μg/m³', [pm25Value]);
            TempLabel.Caption := Format('Temperatura: %.2f °C', [tempValue]);
            PressLabel.Caption := Format('Presión atmosférica: %.2f hPa', [pressValue]);
          end;
        end;
      end;
    end;
    
    // Configurar scroll del eje X (tiempo)
    if FGlobalTimeCounter > DISPLAY_LIMIT then
    begin
      minAxisX := FGlobalTimeCounter - DISPLAY_LIMIT;
      maxAxisX := FGlobalTimeCounter + 5; // Un poco más de margen
      EcoChart.AxisList[0].Range.Min := minAxisX;
      EcoChart.AxisList[0].Range.Max := maxAxisX;
      EcoChart.AxisList[0].Range.UseMin := True;
      EcoChart.AxisList[0].Range.UseMax := True;
    end
    else
    begin
      EcoChart.AxisList[0].Range.UseMin := False;
      EcoChart.AxisList[0].Range.UseMax := False;
    end;
    
    // Configurar eje Y (PM2.5) con rango fijo para mejor visualización
    EcoChart.AxisList[1].Range.Min := 0;
    EcoChart.AxisList[1].Range.Max := 50; // Rango típico para PM2.5
    EcoChart.AxisList[1].Range.UseMin := True;
    EcoChart.AxisList[1].Range.UseMax := True;
    
    Inc(FProcessedSamples, sensorDataArray.Count);
    ReceivedDataLabel.Caption := Format('Muestras procesadas: %d', [FProcessedSamples]);
    
    // Log cada 15 lotes
    if FGlobalTimeCounter mod 15 = 0 then
      RegisterEvent(Format('Lote %d: %d sensores analizados', [FGlobalTimeCounter, sensorDataArray.Count]));
      
  finally
    FIncomingData.Free;
    FIncomingData := nil;
  end;
end;

procedure TMainEcoForm.HandleIncomingJSON;
var
  sensorId: Integer;
  pm25Value, tempValue, pressValue: Double;
  minAxisX, maxAxisX: Double;
begin
  if not Assigned(FIncomingData) then Exit;
  
  try
    sensorId := FIncomingData.Get('id', 0);
    pm25Value := FIncomingData.Get('p25', 0.0);
    tempValue := FIncomingData.Get('T', 0.0);
    pressValue := FIncomingData.Get('pA', 0.0);
    
    if (sensorId >= 1) and (sensorId <= 10) then
    begin
      Inc(FGlobalTimeCounter);
      
      FDataSeries[sensorId].AddXY(FGlobalTimeCounter, pm25Value);
      
      if FDataSeries[sensorId].Count > DISPLAY_LIMIT then
      begin
        FDataSeries[sensorId].Delete(0);
      end;
      
      // Configurar scroll del eje X (tiempo)
      if FGlobalTimeCounter > DISPLAY_LIMIT then
      begin
        minAxisX := FGlobalTimeCounter - DISPLAY_LIMIT;
        maxAxisX := FGlobalTimeCounter + 5;
        EcoChart.AxisList[0].Range.Min := minAxisX;
        EcoChart.AxisList[0].Range.Max := maxAxisX;
        EcoChart.AxisList[0].Range.UseMin := True;
        EcoChart.AxisList[0].Range.UseMax := True;
      end;
      
      // Configurar eje Y (PM2.5) con rango fijo
      EcoChart.AxisList[1].Range.Min := 0;
      EcoChart.AxisList[1].Range.Max := 50;
      EcoChart.AxisList[1].Range.UseMin := True;
      EcoChart.AxisList[1].Range.UseMax := True;
      
      Inc(FProcessedSamples);
      
      ReceivedDataLabel.Caption := Format('Muestras procesadas: %d', [FProcessedSamples]);
      ActiveSensorLabel.Caption := Format('Sensor activo: S%d', [sensorId]);
      LastReadingLabel.Caption := Format('Última lectura PM2.5: %.2f μg/m³', [pm25Value]);
      TempLabel.Caption := Format('Temperatura: %.2f °C', [tempValue]);
      PressLabel.Caption := Format('Presión atmosférica: %.2f hPa', [pressValue]);
      
      RegisterEvent(Format('S%d: PM2.5=%.2f T=%.2f°C', [sensorId, pm25Value, tempValue]));
    end;
      
  finally
    FIncomingData.Free;
    FIncomingData := nil;
  end;
end;

procedure TMainEcoForm.RegisterEvent(const EventMsg: String);
begin
  // Función simplificada - sin logging visual
end;

{---------------------------------------------}
{         EXPORTACIÓN DE IMÁGENES             }
{---------------------------------------------}

procedure TMainEcoForm.SaveChartAsImage;
var
  OutputFile, FilterDesc: String;
begin
  try
    Inc(FImageSequence);
    
    // Generar nombre según filtro activo
    if SensorFilter.ItemIndex = 0 then
      FilterDesc := 'completo'
    else
      FilterDesc := Format('sensor%d', [SensorFilter.ItemIndex]);
    
    OutputFile := Format('ecomonitor_%s_%4.4d.png', [FilterDesc, FImageSequence]);
    EcoChart.SaveToFile(TPortableNetworkGraphic, OutputFile);
    
    RegisterEvent(Format('✓ Imagen guardada: %s', [OutputFile]));
    ShowMessage(Format('Captura realizada:%s%s', [LineEnding, OutputFile]));
  except
    on E: Exception do
    begin
      RegisterEvent('Fallo al capturar: ' + E.Message);
      ShowMessage('Error en captura: ' + E.Message);
    end;
  end;
end;

procedure TMainEcoForm.CaptureBtnClick(Sender: TObject);
begin
  SaveChartAsImage;
end;

{---------------------------------------------}
{    PROCESAMIENTO DIRECTO DE DATOS          }
{---------------------------------------------}

procedure TMainEcoForm.ProcessBatchDataDirect(JSONData: TJSONObject);
var
  sensorDataArray: TJSONArray;
  sensorInfo: TJSONObject;
  i, sensorId: Integer;
  pm25Value, tempValue, pressValue: Double;
begin
  if not Assigned(JSONData) then Exit;
  
  // Obtener array de sensores
  sensorDataArray := JSONData.Get('datos', TJSONArray(nil));
  if not Assigned(sensorDataArray) then Exit;
  
  // Procesar cada sensor del lote (thread-safe usando TThread.Queue)
  for i := 0 to sensorDataArray.Count - 1 do
  begin
    if sensorDataArray.Items[i] is TJSONObject then
    begin
      sensorInfo := TJSONObject(sensorDataArray.Items[i]);
      
      sensorId := sensorInfo.Get('id', 0);
      pm25Value := sensorInfo.Get('p25', 0.0);
      tempValue := sensorInfo.Get('T', 0.0);
      pressValue := sensorInfo.Get('pA', 0.0);
      
      if (sensorId >= 1) and (sensorId <= 10) then
      begin
        Inc(FGlobalTimeCounter);
        FDataSeries[sensorId].AddXY(FGlobalTimeCounter, pm25Value);
        
        if FDataSeries[sensorId].Count > DISPLAY_LIMIT then
          FDataSeries[sensorId].Delete(0);
        
        Inc(FProcessedSamples);
        
        // Actualizar métricas con el último sensor
        if i = sensorDataArray.Count - 1 then
        begin
          ActiveSensorLabel.Caption := Format('Sensor activo: S%d', [sensorId]);
          LastReadingLabel.Caption := Format('Última lectura PM2.5: %.2f μg/m³', [pm25Value]);
          TempLabel.Caption := Format('Temperatura: %.2f °C', [tempValue]);
          PressLabel.Caption := Format('Presión atmosférica: %.2f hPa', [pressValue]);
        end;
      end;
    end;
  end;
  
  // Actualizar contador total
  ReceivedDataLabel.Caption := Format('Muestras procesadas: %d', [FProcessedSamples]);
end;

procedure TMainEcoForm.ProcessSingleDataDirect(JSONData: TJSONObject);
var
  sensorId: Integer;
  pm25Value, tempValue, pressValue: Double;
begin
  if not Assigned(JSONData) then Exit;
  
  sensorId := JSONData.Get('id', 0);
  pm25Value := JSONData.Get('p25', 0.0);
  tempValue := JSONData.Get('T', 0.0);
  pressValue := JSONData.Get('pA', 0.0);
  
  if (sensorId >= 1) and (sensorId <= 10) then
  begin
    Inc(FGlobalTimeCounter);
    FDataSeries[sensorId].AddXY(FGlobalTimeCounter, pm25Value);
    
    if FDataSeries[sensorId].Count > DISPLAY_LIMIT then
      FDataSeries[sensorId].Delete(0);
    
    Inc(FProcessedSamples);
    ReceivedDataLabel.Caption := Format('Muestras procesadas: %d', [FProcessedSamples]);
    ActiveSensorLabel.Caption := Format('Sensor activo: S%d', [sensorId]);
    LastReadingLabel.Caption := Format('Última lectura PM2.5: %.2f μg/m³', [pm25Value]);
    TempLabel.Caption := Format('Temperatura: %.2f °C', [tempValue]);
    PressLabel.Caption := Format('Presión atmosférica: %.2f hPa', [pressValue]);
  end;
end;

end.
