unit MainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, Menus, fphttpserver, httpdefs;

type
  { Thread para el servidor HTTP }
  THTTPServerThread = class(TThread)
  private
    FServer: TFPHTTPServer;
  public
    constructor Create(AServer: TFPHTTPServer);
    procedure Execute; override;
  end;

  { TMainForm }
  TMainForm = class(TForm)
    btnStartServer: TButton;
    btnStopServer: TButton;
    btnClearImages: TButton;
    btnExit: TButton;
    edtPort: TEdit;
    lblImageCount: TLabel;
    lblPort: TLabel;
    lblStatus: TLabel;
    MainMenu1: TMainMenu;
    miAbout: TMenuItem;
    miClearImages: TMenuItem;
    miEdit: TMenuItem;
    miExit: TMenuItem;
    miHelp: TMenuItem;
    miSeparator1: TMenuItem;
    miServer: TMenuItem;
    miStartServer: TMenuItem;
    miStopServer: TMenuItem;
    PanelTitle: TPanel;
    PanelControls: TPanel;
    PanelImages: TPanel;
    // Paneles para imágenes (5x5 = 25 paneles)
    Panel1, Panel2, Panel3, Panel4, Panel5: TPanel;
    Panel6, Panel7, Panel8, Panel9, Panel10: TPanel;
    Panel11, Panel12, Panel13, Panel14, Panel15: TPanel;
    Panel16, Panel17, Panel18, Panel19, Panel20: TPanel;
    Panel21, Panel22, Panel23, Panel24, Panel25: TPanel;
    Timer1: TTimer;
    
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure btnStartServerClick(Sender: TObject);
    procedure btnStopServerClick(Sender: TObject);
    procedure btnClearImagesClick(Sender: TObject);
    procedure btnExitClick(Sender: TObject);
    procedure Timer1Timer(Sender: TObject);
    
  private
    FHTTPServer: TFPHTTPServer;
    FServerThread: THTTPServerThread;
    FImageCount: Integer;
    FServerStarted: Boolean;
    FPendingImageStream: TMemoryStream;
    
    procedure HandleRequest(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
      var AResponse: TFPHTTPConnectionResponse);
    procedure StartHTTPServer;
    procedure StopHTTPServer;
    procedure UpdateStatus(const AMessage: string);
    procedure UpdateImageCount;
    procedure ClearAllImages;
    function GetPanelByIndex(Index: Integer): TPanel;
    function GetAvailablePanelIndex: Integer;
    procedure LoadImageToPanel(AImageStream: TStream; APanelIndex: Integer);
    procedure LoadImageSync;
    
  public

  end;

var
  frmMain: TMainForm;

implementation

{$R *.lfm}

const
  MAX_IMAGES = 25;
  MAX_IMAGE_SIZE = 10 * 1024 * 1024; // 10 MB
  DEFAULT_PORT = 9090;

{---------------------------------------------}
{           THREAD DEL SERVIDOR HTTP          }
{---------------------------------------------}



procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  // Detener el servidor antes de cerrar si está activo
  if FServerStarted then
  begin
    StopHTTPServer;
  end;
  CanClose := True;
end;

{---------------------------------------------}
{           THREAD DEL SERVIDOR HTTP          }
{---------------------------------------------}

constructor THTTPServerThread.Create(AServer: TFPHTTPServer);
begin
  inherited Create(True); // Crear suspendido
  FreeOnTerminate := False;
  FServer := AServer;
end;

procedure THTTPServerThread.Execute;
begin
  try
    if Assigned(FServer) then
    begin
      FServer.Active := True; // Esto bloquea este thread, no el GUI
    end;
  except
    on E: Exception do
    begin
      // Manejar error del servidor
    end;
  end;
end;

{---------------------------------------------}
{          CONFIGURACIÓN DEL FORM             }
{---------------------------------------------}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  Randomize; // Inicializar generador de números aleatorios
  FImageCount := 0;
  FServerStarted := False;
  
  // Configuración inicial
  edtPort.Text := '9090';
  lblStatus.Caption := 'IMAGE HTTP SERVER - Presiona "Iniciar Servidor"';
  lblImageCount.Caption := 'Imágenes: 0/25';
  
  btnStartServer.Enabled := True;
  btnStopServer.Enabled := False;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  // Detener el thread primero
  if Assigned(FServerThread) then
  begin
    FServerThread.Terminate;
    FServerThread.WaitFor;
    FServerThread.Free;
  end;
  
  // Luego detener el servidor
  if Assigned(FHTTPServer) then
  begin
    FHTTPServer.Active := False;
    FHTTPServer.Free;
  end;
end;



{---------------------------------------------}
{         EVENTOS DE BOTONES Y MENÚ           }
{---------------------------------------------}

procedure TMainForm.btnStartServerClick(Sender: TObject);
begin
  if not FServerStarted then
  begin
    StartHTTPServer;
    FServerStarted := True;
    btnStartServer.Enabled := False;
    btnStartServer.Caption := 'Servidor Activo';
  end;
end;

procedure TMainForm.btnStopServerClick(Sender: TObject);
begin
  if FServerStarted then
  begin
    StopHTTPServer;
    FServerStarted := False;
    btnStartServer.Enabled := True;
    btnStartServer.Caption := 'Iniciar Servidor';
  end;
end;

procedure TMainForm.btnClearImagesClick(Sender: TObject);
begin
  ClearAllImages;
end;

procedure TMainForm.btnExitClick(Sender: TObject);
begin
  Close;
end;





{---------------------------------------------}
{       MANEJO DEL SERVIDOR HTTP              }
{---------------------------------------------}

procedure TMainForm.StartHTTPServer;
begin
  try
    FHTTPServer := TFPHTTPServer.Create(nil);
    FHTTPServer.Port := 9090;
    FHTTPServer.Threaded := False; // El thread lo manejamos nosotros
    FHTTPServer.OnRequest := @HandleRequest;
    
    // Crear y arrancar el thread
    FServerThread := THTTPServerThread.Create(FHTTPServer);
    FServerThread.Start;

    lblStatus.Caption := 'IMAGE HTTP SERVER - Puerto: 9090 [ACTIVO]';
  except
    on E: Exception do
      lblStatus.Caption := 'IMAGE HTTP SERVER - ERROR: ' + E.Message;
  end;
end;

procedure TMainForm.StopHTTPServer;
begin
  try
    // Detener el thread primero
    if Assigned(FServerThread) then
    begin
      FServerThread.Terminate;
      FServerThread.WaitFor;
      FServerThread.Free;
      FServerThread := nil;
    end;
    
    // Luego detener el servidor
    if Assigned(FHTTPServer) then
    begin
      FHTTPServer.Active := False;
      FHTTPServer.Free;
      FHTTPServer := nil;
    end;
    
    lblStatus.Caption := 'IMAGE HTTP SERVER - Servidor detenido';
  except
    on E: Exception do
      lblStatus.Caption := 'IMAGE HTTP SERVER - Error al detener: ' + E.Message;
  end;
end;

{---------------------------------------------}
{       MANEJO DE PETICIONES HTTP             }
{---------------------------------------------}

procedure TMainForm.HandleRequest(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
  var AResponse: TFPHTTPConnectionResponse);
var
  ImageStream: TMemoryStream;
begin
  if (ARequest.Method = 'POST') and (ARequest.URI = '/upload_image') then
  begin
    // Validar tamaño máximo (5 MB)
    if ARequest.ContentLength > (5 * 1024 * 1024) then
    begin
      AResponse.Code := 400;
      AResponse.ContentType := 'text/plain';
      AResponse.Content := 'Imagen demasiado grande (>5MB)';
      Exit;
    end;

    ImageStream := TMemoryStream.Create;
    try
      // Copiar el contenido recibido (ARequest.Content es un string)
      if Length(ARequest.Content) > 0 then
      begin
        ImageStream.WriteBuffer(ARequest.Content[1], Length(ARequest.Content));
        ImageStream.Position := 0;
      end
      else
      begin
        AResponse.Code := 400;
        AResponse.ContentType := 'text/plain';
        AResponse.Content := 'No se recibieron datos.';
        Exit;
      end;

      if FImageCount < 25 then
      begin
        // Guardar el stream para usarlo en el hilo principal
        FPendingImageStream := ImageStream;
        
        // Sincronizar con el hilo principal para actualizar la UI
        TThread.Synchronize(nil, @LoadImageSync);

        AResponse.Code := 200;
        AResponse.ContentType := 'text/plain';
        AResponse.Content := 'Imagen recibida correctamente. Total: ' + IntToStr(FImageCount);
      end
      else
      begin
        // Cuando llega a 25, reemplazar una imagen aleatoria
        FPendingImageStream := ImageStream;
        TThread.Synchronize(nil, @LoadImageSync);
        
        AResponse.Code := 200;
        AResponse.ContentType := 'text/plain';
        AResponse.Content := 'Imagen recibida y reemplazada en posición aleatoria';
      end;
    except
      on E: Exception do
      begin
        AResponse.Code := 500;
        AResponse.ContentType := 'text/plain';
        AResponse.Content := 'Error al procesar imagen: ' + E.Message;
      end;
    end;
    ImageStream.Free;
  end
  else
  begin
    AResponse.Code := 404;
    AResponse.ContentType := 'text/plain';
    AResponse.Content := 'Endpoint no encontrado. Use POST /upload_image';
  end;
end;

{---------------------------------------------}
{         PROCESAMIENTO DE IMÁGENES           }
{---------------------------------------------}



function TMainForm.GetAvailablePanelIndex: Integer;
begin
  if FImageCount < MAX_IMAGES then
    Result := FImageCount
  else
    Result := Random(MAX_IMAGES);
end;

procedure TMainForm.LoadImageToPanel(AImageStream: TStream; APanelIndex: Integer);
var
  Panel: TPanel;
  Image: TImage;
begin
  Panel := GetPanelByIndex(APanelIndex);
  if not Assigned(Panel) then Exit;
  
  // Liberar imagen previa
  while Panel.ControlCount > 0 do
    Panel.Controls[0].Free;
  
  Panel.Caption := '';
  Panel.Color := clDefault;
  
  Image := TImage.Create(Panel);
  Image.Parent := Panel;
  Image.Align := alClient;
  Image.Stretch := True;
  Image.Proportional := True;
  Image.Center := True;
  
  try
    AImageStream.Position := 0;
    Image.Picture.LoadFromStream(AImageStream);
    Panel.Color := clLime; // Indicar que la imagen se cargó correctamente
  except
    on E: Exception do
    begin
      Panel.Caption := 'Error';
      Panel.Color := clRed;
      Image.Free;
    end;
  end;
end;



{---------------------------------------------}
{            FUNCIONES AUXILIARES             }
{---------------------------------------------}

function TMainForm.GetPanelByIndex(Index: Integer): TPanel;
begin
  case Index of
    0: Result := Panel1;   1: Result := Panel2;   2: Result := Panel3;   3: Result := Panel4;   4: Result := Panel5;
    5: Result := Panel6;   6: Result := Panel7;   7: Result := Panel8;   8: Result := Panel9;   9: Result := Panel10;
    10: Result := Panel11; 11: Result := Panel12; 12: Result := Panel13; 13: Result := Panel14; 14: Result := Panel15;
    15: Result := Panel16; 16: Result := Panel17; 17: Result := Panel18; 18: Result := Panel19; 19: Result := Panel20;
    20: Result := Panel21; 21: Result := Panel22; 22: Result := Panel23; 23: Result := Panel24; 24: Result := Panel25;
  else
    Result := nil;
  end;
end;

procedure TMainForm.UpdateStatus(const AMessage: string);
begin
  lblStatus.Caption := AMessage;
  PanelTitle.Caption := 'IMAGE HTTP SERVER v2.0 - ' + AMessage;
end;

procedure TMainForm.UpdateImageCount;
begin
  lblImageCount.Caption := Format('Imágenes: %d/%d', [FImageCount, MAX_IMAGES]);
end;

procedure TMainForm.ClearAllImages;
var
  i: Integer;
  Panel: TPanel;
begin
  if MessageDlg('Limpiar imágenes', 
                '¿Deseas eliminar todas las imágenes cargadas?', 
                mtConfirmation, [mbYes, mbNo], 0) = mrYes then
  begin
    for i := 0 to MAX_IMAGES - 1 do
    begin
      Panel := GetPanelByIndex(i);
      if Assigned(Panel) then
      begin
        while Panel.ControlCount > 0 do
          Panel.Controls[0].Free;
        Panel.Caption := 'Imagen ' + IntToStr(i + 1);
        Panel.Color := clDefault;
      end;
    end;
    
    FImageCount := 0;
    
    UpdateImageCount;
    UpdateStatus('Imágenes limpiadas - Servidor activo');
  end;
end;



procedure TMainForm.LoadImageSync;
var
  PanelIndex: Integer;
begin
  if Assigned(FPendingImageStream) then
  begin
    if FImageCount < MAX_IMAGES then
    begin
      // Cargar en el siguiente panel disponible
      LoadImageToPanel(FPendingImageStream, GetAvailablePanelIndex);
      Inc(FImageCount);
      UpdateImageCount;
      UpdateStatus('Servidor activo - Imágenes: ' + IntToStr(FImageCount) + '/' + IntToStr(MAX_IMAGES));
    end
    else
    begin
      // Reemplazar una imagen aleatoria
      PanelIndex := Random(MAX_IMAGES);
      LoadImageToPanel(FPendingImageStream, PanelIndex);
      UpdateStatus('Servidor activo - Imagen reemplazada aleatoriamente');
    end;
    
    // IMPORTANTE: NO liberar aquí el stream, se libera en HandleRequest
    FPendingImageStream := nil;
  end;
end;

procedure TMainForm.Timer1Timer(Sender: TObject);
begin
  // Timer no necesario con este patrón
end;

end.
