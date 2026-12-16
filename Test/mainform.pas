unit MainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls,
  DB, Grids, DBGrids, ZConnection, ZDataset, FLDBGrid;

type

  { TfrmMain }

  TfrmMain = class(TForm)
    conMain: TZConnection;
    procedure FormCreate(Sender: TObject);
  private
    FGrid: TFLDBGrid;
    FQuery: TZQuery;
    FSource: TDataSource;
    FLastTitleClick: string;
    procedure GridGetCellParams(Sender: TObject; Field: TField; AFont: TFont;
      var Background: TColor; Highlight: Boolean);
    procedure GridTitleClick(Column: TColumn);
    procedure GridFilterChanged(Sender: TObject);
    function AddColumn(const AField: string; AWidth: Integer): TFLColumn;
    procedure SetupFooters;
    procedure SetupBands;
    procedure FillFilterLists;
    function CountRows: Integer;
    function FilterEditorVisible: Boolean;
    procedure SelfTest;
  public
  end;

var
  frmMain: TfrmMain;

implementation

{$R *.lfm}

procedure TfrmMain.FormCreate(Sender: TObject);
begin
  // dataset: City table from World.db3 (connection already in the form)
  FQuery := TZQuery.Create(Self);
  FQuery.Connection := conMain;
  FQuery.SQL.Text :=
    'SELECT ID, Name, CountryCode, District, Population FROM City ORDER BY Name';
  FSource := TDataSource.Create(Self);
  FSource.DataSet := FQuery;

  // grid under test: created at runtime (component package not installed yet)
  FGrid := TFLDBGrid.Create(Self);
  FGrid.Parent := Self;
  FGrid.Align := alClient;
  // Zeos maps SQLite TEXT fields to ftMemo: show the real text, not (MEMO)
  FGrid.Options := FGrid.Options + [dgDisplayMemoText];
  FGrid.DataSource := FSource;
  FGrid.OnGetCellParams := @GridGetCellParams;
  FGrid.OnTitleClick := @GridTitleClick;
  FGrid.OnFilterChanged := @GridFilterChanged;

  // Persistent columns: automatic ones are destroyed when the dataset closes
  // (LinkActive -> RemoveAutomaticColumns), which also kills the TFLColumn
  // footer/band/filter settings - and re-opening the query from OnTitleClick
  // is exactly such a close.
  FGrid.OptionsExtra := FGrid.OptionsExtra - [dgeAutoColumns];
  AddColumn('ID', 60);
  AddColumn('Name', 180);
  AddColumn('CountryCode', 80);
  AddColumn('District', 140);
  AddColumn('Population', 100);

  FQuery.Open;
  FGrid.ExOptions := [eoShowFooter, eoDrawBands, eoShowFilterBar,
    eoFilterAutoApply, eoAnyKeyFilter];
  FGrid.AutoSort := True;
  FGrid.LayoutFile := ExtractFilePath(ParamStr(0)) + 'testgrid.ini';
  FGrid.ExOptions := FGrid.ExOptions + [eoAutoSave, eoAutoLoad];
  SetupFooters;
  SetupBands;
  FillFilterLists;
  if ParamStr(1) = '--selftest' then
    SelfTest;
end;

{ Walks the dataset: with a Zeos filter this visits the accepted rows only. }
function TfrmMain.CountRows: Integer;
begin
  Result := 0;
  FQuery.DisableControls;
  try
    FQuery.First;
    while not FQuery.Eof do
    begin
      Inc(Result);
      FQuery.Next;
    end;
  finally
    FQuery.EnableControls;
  end;
end;

{ True while the grid's filter combo is on screen (it is a child component). }
function TfrmMain.FilterEditorVisible: Boolean;
var
  i: Integer;
begin
  Result := False;
  for i := 0 to FGrid.ComponentCount - 1 do
    if (FGrid.Components[i] is TComboBox) and
      TComboBox(FGrid.Components[i]).Visible then
      Exit(True);
end;

{ Headless check of the two paths that need a mouse otherwise: the title
  click (which closes and re-opens the query) and the column filters. }
procedure TfrmMain.SelfTest;
var
  LRows, LFiltered: Integer;
  LAsc, LDesc: string;
begin
  // 1. a close/re-open must keep the columns (this was the title-click AV:
  //    automatic columns are destroyed by LinkActive(False))
  FQuery.Close;
  FQuery.Open;
  if FGrid.Columns.Count <> 5 then
  begin
    Caption := Format('SELFTEST FAIL: %d columns left after a re-open',
      [FGrid.Columns.Count]);
    Exit;
  end;
  // 2. integrated sorting (AutoSort -> dataset SortedFields). The in-memory
  //    order is byte-based, so it is not comparable with the SQL one.
  FGrid.SortByColumn(FGrid.Columns[1], False);
  FQuery.First;
  LAsc := FQuery.FieldByName('Name').AsString;
  FGrid.SortByColumn(FGrid.Columns[1], True);
  FQuery.First;
  LDesc := FQuery.FieldByName('Name').AsString;
  if AnsiCompareText(LAsc, LDesc) >= 0 then
  begin
    Caption := Format('SELFTEST FAIL: sort asc=%s desc=%s', [LAsc, LDesc]);
    Exit;
  end;

  // 3. filters: CountryCode = ESP must shrink the row set
  LRows := CountRows;
  TFLColumn(FGrid.Columns[2]).FilterValue := 'ESP';
  FGrid.ApplyFilter;
  LFiltered := CountRows;
  if (LFiltered <= 0) or (LFiltered >= LRows) then
  begin
    Caption := Format('SELFTEST FAIL: filter %d -> %d rows', [LRows, LFiltered]);
    Exit;
  end;

  // 3. sorting again with a filter in place must keep the filter applied
  FGrid.SortByColumn(FGrid.Columns[1], True);
  if CountRows <> LFiltered then
  begin
    Caption := Format('SELFTEST FAIL: sort dropped the filter %d -> %d rows',
      [LFiltered, CountRows]);
    Exit;
  end;

  // 4. layout round-trip
  FGrid.Columns[1].Width := 173;
  FGrid.SaveLayout('');
  FGrid.Columns[1].Width := 40;
  FGrid.Columns[1].Visible := False;
  FGrid.LoadLayout('');
  if (FGrid.Columns[1].Width <> 173) or not FGrid.Columns[1].Visible then
  begin
    Caption := Format('SELFTEST FAIL: layout w=%d visible=%s',
      [FGrid.Columns[1].Width, BoolToStr(FGrid.Columns[1].Visible, True)]);
    Exit;
  end;

  // 5. the filter editor must survive a filter apply: filtering scrolls the
  //    grid (TopLeftChanged), which used to close the editor mid-typing
  FGrid.ShowFilterEditor(TFLColumn(FGrid.Columns[3]));
  TFLColumn(FGrid.Columns[3]).FilterValue := 'Madrid';
  FGrid.ApplyFilter;
  if not FilterEditorVisible then
  begin
    Caption := 'SELFTEST FAIL: the filter editor closed after applying';
    Exit;
  end;

  Caption := Format('SELFTEST OK: re-open kept %d columns, sort asc/desc ' +
    '(%s / %s), filter CountryCode=ESP %d -> %d rows, sort kept the filter, ' +
    'editor still open over District after a filter apply, layout round-trip ok',
    [FGrid.Columns.Count, LAsc, LDesc, LRows, LFiltered]);
end;

function TfrmMain.AddColumn(const AField: string; AWidth: Integer): TFLColumn;
begin
  Result := TFLColumn(FGrid.Columns.Add);
  Result.FieldName := AField;
  Result.Title.Caption := AField;
  Result.Width := AWidth;
end;

procedure TfrmMain.FillFilterLists;
var
  LQuery: TZQuery;

  procedure Feed(const AField: string; ATarget: TStrings);
  begin
    LQuery.SQL.Text := Format
      ('SELECT DISTINCT %s FROM City WHERE %s IS NOT NULL ORDER BY 1',
      [AField, AField]);
    LQuery.Open;
    ATarget.Clear;
    while not LQuery.Eof do
    begin
      ATarget.Add(LQuery.Fields[0].AsString);
      LQuery.Next;
    end;
    LQuery.Close;
  end;

var
  i: Integer;
begin
  LQuery := TZQuery.Create(Self);
  try
    LQuery.Connection := conMain;
    for i := 0 to FGrid.Columns.Count - 1 do
    begin
      if not (FGrid.Columns[i] is TFLColumn) then
        Continue;
      if TFLColumn(FGrid.Columns[i]).FieldName = 'CountryCode' then
        Feed('CountryCode', TFLColumn(FGrid.Columns[i]).FilterList)
      else if TFLColumn(FGrid.Columns[i]).FieldName = 'District' then
        Feed('District', TFLColumn(FGrid.Columns[i]).FilterList);
    end;
  finally
    LQuery.Free;
  end;
end;

procedure TfrmMain.GridFilterChanged(Sender: TObject);
begin
  FGrid.CalculateTotals; // footers reflect the filtered rows
  Caption := 'Test component - filter changed';
end;

procedure TfrmMain.SetupBands;
var
  i: Integer;
  LCol: TFLColumn;
begin
  FGrid.ExOptions := FGrid.ExOptions + [eoDrawBands];
  FGrid.Bands.Add('Identity');
  FGrid.Bands.Add('Location');
  FGrid.Bands.Add('Numbers');
  FGrid.BandsFont.Style := [fsBold];
  for i := 0 to FGrid.Columns.Count - 1 do
  begin
    if not (FGrid.Columns[i] is TFLColumn) then
      Continue;
    LCol := TFLColumn(FGrid.Columns[i]);
    if (LCol.FieldName = 'ID') or (LCol.FieldName = 'Name') then
      LCol.BandIndex := 0
    else if (LCol.FieldName = 'CountryCode') or
      (LCol.FieldName = 'District') then
      LCol.BandIndex := 1
    else if LCol.FieldName = 'Population' then
      LCol.BandIndex := 2;
  end;
end;

procedure TfrmMain.SetupFooters;
var
  i: Integer;
  LCol: TFLColumn;
begin
  for i := 0 to FGrid.Columns.Count - 1 do
  begin
    if not (FGrid.Columns[i] is TFLColumn) then
      Continue;
    LCol := TFLColumn(FGrid.Columns[i]);
    if LCol.FieldName = 'Population' then
    begin
      LCol.FooterType := ftSum;
      LCol.FooterText := 'Sum: %'; // % = placeholder for the value
    end
    else if LCol.FieldName = 'ID' then
      LCol.FooterType := ftCount
    else if LCol.FieldName = 'District' then
      LCol.FooterType := ftMax; // text max: exercises the Variant compare
  end;
  FGrid.CalculateTotals;
end;

procedure TfrmMain.GridGetCellParams(Sender: TObject; Field: TField;
  AFont: TFont; var Background: TColor; Highlight: Boolean);
begin
  if Highlight then Exit;
  if (Field.FieldName = 'Population') and (Field.AsInteger >= 1000000) then
  begin
    Background := $00CCFFCC; // light green
    AFont.Color := clNavy;
    AFont.Style := [fsBold];
  end
  else if (Field.FieldName = 'Name') and (Field.AsString[1] <= 'C') then
    Background := $00E8E8FF; // pale blue
end;

{ con eoAutoSort ordina la griglia (SortedFields del dataset): qui resta solo
  la traccia che LCL ha davvero generato il click sul titolo. }
procedure TfrmMain.GridTitleClick(Column: TColumn);
begin
  FLastTitleClick := Column.FieldName;
end;

end.
