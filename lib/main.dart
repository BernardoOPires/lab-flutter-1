import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const MeuApp());
}

class MeuApp extends StatelessWidget {
  const MeuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lista de Compras',
      theme: ThemeData(primarySwatch: Colors.blue, useMaterial3: true),
      home: const PaginaInicial(),
    );
  }
}

class PaginaInicial extends StatefulWidget {
  const PaginaInicial({super.key});

  @override
  State<PaginaInicial> createState() => _PaginaInicialState();
}

class _PaginaInicialState extends State<PaginaInicial> {
  List<String> itensCompra = [];
  List<bool> itensComprados = [];
  List<String> itensCategoria = [];

  final String _prefsKey = 'minha_lista_compras_v1';
  static const _dur = Duration(milliseconds: 250);
  static const _durFast = Duration(milliseconds: 180);
  static const _curve = Curves.easeInOut;

  final TextEditingController controladorTexto = TextEditingController();
  final TextEditingController _ctrlBusca = TextEditingController();

  final List<String> _categoriasBase = [
    'Geral',
    'Mercado',
    'Hortifruti',
    'Higiene',
    'Limpeza',
    'Bebidas',
  ];
  final _statusOpts = ['Todos', 'Comprados', 'Pendentes'];

  String _categoriaAtual = 'Geral';
  String _filtroCategoria = 'Todas';
  String _filtroStatus = 'Todos';
  String _busca = '';

  bool get _temTexto => controladorTexto.text.trim().isNotEmpty;

  String? _ultimoItemRemovido;
  int? _ultimoIndiceRemovido;
  String? _ultimaCategoriaRemovida;
  bool? _ultimoCompradoRemovido;

  @override
  void initState() {
    super.initState();
    _carregarLista();
    controladorTexto.addListener(() => setState(() {}));
  }

  Future<void> _carregarLista() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) {
        await prefs.remove(_prefsKey);
        return;
      }
      final novasDescricoes = <String>[];
      final novosMarcados = <bool>[];
      final novasCategorias = <String>[];
      for (final e in decoded) {
        if (e is Map) {
          final titulo = e['titulo'];
          final comprado = e['comprado'];
          final categoria = e['categoria'];
          if (titulo is String) {
            novasDescricoes.add(titulo);
            novosMarcados.add(comprado is bool ? comprado : false);
            novasCategorias.add(categoria is String ? categoria : 'Geral');
          }
        } else if (e is String) {
          novasDescricoes.add(e);
          novosMarcados.add(false);
          novasCategorias.add('Geral');
        }
      }
      setState(() {
        itensCompra = novasDescricoes;
        itensComprados = novosMarcados;
        itensCategoria = novasCategorias;
      });
      await _salvarLista();
    } catch (_) {}
  }

  Future<void> _salvarLista() async {
    final prefs = await SharedPreferences.getInstance();
    final data = List.generate(itensCompra.length, (i) {
      final comprado = (i < itensComprados.length) ? itensComprados[i] : false;
      final categoria = (i < itensCategoria.length)
          ? itensCategoria[i]
          : 'Geral';
      return {
        'titulo': itensCompra[i],
        'comprado': comprado,
        'categoria': categoria,
      };
    });
    await prefs.setString(_prefsKey, jsonEncode(data));
  }

  String _exportJsonString() {
    final data = List.generate(itensCompra.length, (i) {
      final comprado = (i < itensComprados.length) ? itensComprados[i] : false;
      final categoria = (i < itensCategoria.length)
          ? itensCategoria[i]
          : 'Geral';
      return {
        'titulo': itensCompra[i],
        'comprado': comprado,
        'categoria': categoria,
      };
    });
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  String _exportReadableText() {
    final buffer = StringBuffer();
    buffer.writeln('Lista de Compras');
    buffer.writeln('');
    final categorias = <String>{...itensCategoria, ..._categoriasBase}.toList()
      ..sort();
    for (final cat in categorias) {
      final idxs = List.generate(itensCompra.length, (i) => i).where((i) {
        final c = i < itensCategoria.length ? itensCategoria[i] : 'Geral';
        return c == cat;
      }).toList();
      if (idxs.isEmpty) continue;
      buffer.writeln('[$cat]');
      for (final i in idxs) {
        final mark = itensComprados[i] ? '✔' : '•';
        buffer.writeln('  $mark ${itensCompra[i]}');
      }
      buffer.writeln('');
    }
    return buffer.toString().trimRight();
  }

  Future<void> _shareList() async {
    final texto = _exportReadableText();
    final json = _exportJsonString();
    final payload = '$texto\n\nJSON:\n$json';
    await Share.share(payload, subject: 'Minha Lista de Compras');
  }

  Future<void> _copyJsonToClipboard() async {
    final json = _exportJsonString();
    await Clipboard.setData(ClipboardData(text: json));
    _mostrarMensagem('JSON copiado');
  }

  Future<void> _importFromJsonDialog() async {
    final ctrl = TextEditingController();
    bool ok = false;
    await showDialog(
      context: context,
      builder: (_) {
        return AlertDialog(
          title: const Text('Importar de JSON'),
          content: SizedBox(
            width: 500,
            child: TextField(
              controller: ctrl,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText:
                    '[ { "titulo": "...", "comprado": false, "categoria": "Geral" } ]',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () {
                ok = true;
                Navigator.pop(context);
              },
              child: const Text('Importar'),
            ),
          ],
        );
      },
    );
    if (!ok) return;
    final raw = ctrl.text.trim();
    if (raw.isEmpty) return;
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is! List) {
        _mostrarMensagem('Formato inválido');
        return;
      }
      final novasDescricoes = <String>[];
      final novosMarcados = <bool>[];
      final novasCategorias = <String>[];
      for (final e in decoded) {
        if (e is Map) {
          final titulo = e['titulo'];
          final comprado = e['comprado'];
          final categoria = e['categoria'];
          if (titulo is String) {
            novasDescricoes.add(titulo);
            novosMarcados.add(comprado is bool ? comprado : false);
            novasCategorias.add(categoria is String ? categoria : 'Geral');
          }
        }
      }
      if (novasDescricoes.isEmpty) {
        _mostrarMensagem('Nada para importar');
        return;
      }
      setState(() {
        itensCompra = novasDescricoes;
        itensComprados = novosMarcados;
        itensCategoria = novasCategorias;
      });
      await _salvarLista();
      _mostrarMensagem('Lista importada');
    } catch (_) {
      _mostrarMensagem('JSON inválido');
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = itensCompra.length;
    final qtdComprados = itensComprados.where((c) => c).length;
    final restantes = total - qtdComprados;
    final progresso = total == 0 ? 0.0 : (qtdComprados / total);
    final categoriasDisponiveis = <String>{
      ..._categoriasBase,
      ...itensCategoria,
    }.toList()..sort();
    final List<int> indicesVisiveis =
        List.generate(itensCompra.length, (i) => i).where((i) {
          final cat = i < itensCategoria.length ? itensCategoria[i] : 'Geral';
          if (_filtroCategoria != 'Todas' && cat != _filtroCategoria)
            return false;
          final nome = itensCompra[i].toLowerCase();
          if (_busca.isNotEmpty && !nome.contains(_busca.toLowerCase()))
            return false;
          switch (_filtroStatus) {
            case 'Comprados':
              if (!itensComprados[i]) return false;
              break;
            case 'Pendentes':
              if (itensComprados[i]) return false;
              break;
          }
          return true;
        }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Minha Lista de Compras'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Compartilhar',
            onPressed: _shareList,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              switch (v) {
                case 'copiar':
                  _copyJsonToClipboard();
                  break;
                case 'importar':
                  _importFromJsonDialog();
                  break;
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'copiar', child: Text('Copiar JSON')),
              const PopupMenuItem(
                value: 'importar',
                child: Text('Importar de JSON'),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.clear_all),
            onPressed: limparLista,
            tooltip: 'Limpar lista',
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.3),
                  spreadRadius: 1,
                  blurRadius: 3,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controladorTexto,
                    decoration: const InputDecoration(
                      hintText: 'Digite um item para comprar...',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.add_shopping_cart),
                    ),
                    onSubmitted: (_) => adicionarItem(),
                  ),
                ),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _categoriaAtual,
                  items: categoriasDisponiveis
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _categoriaAtual = v ?? 'Geral'),
                ),
                const SizedBox(width: 8),
                AnimatedScale(
                  scale: _temTexto ? 1.0 : 0.92,
                  duration: _durFast,
                  curve: _curve,
                  child: ElevatedButton.icon(
                    onPressed: _temTexto ? adicionarItem : null,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _ctrlBusca,
              decoration: const InputDecoration(
                hintText: 'Buscar item...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _busca = v),
            ),
          ),
          AnimatedSize(
            duration: _dur,
            curve: _curve,
            alignment: Alignment.topCenter,
            child: total == 0
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: Column(
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _chipFiltro(
                                'Todas',
                                selecionado: _filtroCategoria == 'Todas',
                              ),
                              const SizedBox(width: 8),
                              ...categoriasDisponiveis.map((c) {
                                final sel = _filtroCategoria == c;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: _chipFiltro(c, selecionado: sel),
                                );
                              }).toList(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _statusOpts
                                .map(
                                  (s) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      label: Text(s),
                                      selected: _filtroStatus == s,
                                      onSelected: (_) =>
                                          setState(() => _filtroStatus = s),
                                      selectedColor: Colors.blue.withOpacity(
                                        0.2,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _criarEstatistica(
                              'Total',
                              '$total',
                              Icons.list,
                              Colors.blue,
                            ),
                            _criarEstatistica(
                              'Comprados',
                              '$qtdComprados',
                              Icons.check_circle,
                              Colors.green,
                            ),
                            _criarEstatistica(
                              'Restantes',
                              '$restantes',
                              Icons.pending,
                              Colors.orange,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: progresso),
                          duration: _dur,
                          curve: _curve,
                          builder: (context, value, _) {
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: value,
                                minHeight: 8,
                                backgroundColor: Colors.grey[300],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: _dur,
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: _curve,
              child: itensCompra.isEmpty
                  ? _buildEmpty()
                  : ListView.builder(
                      key: const ValueKey('listView'),
                      padding: const EdgeInsets.all(8),
                      itemCount: indicesVisiveis.length,
                      itemBuilder: (context, idx) {
                        final i = indicesVisiveis[idx];
                        final foiComprado = itensComprados[i];
                        final itemTexto = itensCompra[i];
                        final categoria = i < itensCategoria.length
                            ? itensCategoria[i]
                            : 'Geral';
                        return Dismissible(
                          key: ValueKey('item_${itemTexto}_${categoria}_$i'),
                          direction: DismissDirection.endToStart,
                          confirmDismiss: (_) async {
                            return await _mostrarConfirmacaoRemocao(i);
                          },
                          onDismissed: (_) {
                            _removerItemComUndo(i, viaSwipe: true);
                          },
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            margin: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.red.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.delete, color: Colors.red),
                          ),
                          child: AnimatedSize(
                            duration: _dur,
                            curve: _curve,
                            alignment: Alignment.topCenter,
                            child: AnimatedOpacity(
                              duration: _durFast,
                              curve: _curve,
                              opacity: foiComprado ? 0.7 : 1,
                              child: AnimatedContainer(
                                duration: _dur,
                                curve: _curve,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: foiComprado
                                      ? Colors.green[50]
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: foiComprado
                                        ? Colors.green.withOpacity(0.3)
                                        : Colors.grey.withOpacity(0.2),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.04),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: ListTile(
                                  leading: Checkbox(
                                    value: foiComprado,
                                    onChanged: (valor) =>
                                        marcarComoComprado(i, valor ?? false),
                                  ),
                                  title: AnimatedDefaultTextStyle(
                                    duration: _dur,
                                    style: TextStyle(
                                      decoration: foiComprado
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: foiComprado
                                          ? Colors.grey
                                          : Colors.black,
                                      fontSize: 16,
                                      fontWeight: foiComprado
                                          ? FontWeight.w400
                                          : FontWeight.w500,
                                    ),
                                    child: Text(itemTexto),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: _chipCategoria(categoria),
                                    ),
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.delete,
                                      color: Colors.red,
                                    ),
                                    onPressed: () =>
                                        mostrarConfirmacaoRemocao(i),
                                  ),
                                  onTap: () =>
                                      marcarComoComprado(i, !foiComprado),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty() {
    return Center(
      key: const ValueKey('empty'),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.shopping_cart_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          const Text(
            'Sua lista está vazia!',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const Text(
            'Adicione itens para começar suas compras',
            style: TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _criarEstatistica(
    String titulo,
    String valor,
    IconData icone,
    Color cor,
  ) {
    return Column(
      children: [
        Icon(icone, color: cor, size: 24),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: _dur,
          transitionBuilder: (child, anim) =>
              ScaleTransition(scale: anim, child: child),
          child: Text(
            valor,
            key: ValueKey('$titulo-$valor'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: cor,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(titulo, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  void adicionarItem() {
    final novoItem = controladorTexto.text.trim();
    if (novoItem.isEmpty) return;
    if (itensCompra.contains(novoItem)) {
      _mostrarMensagem('Este item já está na sua lista!');
      return;
    }
    setState(() {
      itensCompra.add(novoItem);
      itensComprados.add(false);
      itensCategoria.add(_categoriaAtual);
      controladorTexto.clear();
    });
    _salvarLista();
    _mostrarMensagem('Item "$novoItem" adicionado!');
  }

  void _removerItemComUndo(int indice, {bool viaSwipe = false}) {
    final itemRemovido = itensCompra[indice];
    setState(() {
      _ultimoItemRemovido = itensCompra.removeAt(indice);
      _ultimoIndiceRemovido = indice;
      _ultimaCategoriaRemovida = itensCategoria.removeAt(indice);
      _ultimoCompradoRemovido = itensComprados.removeAt(indice);
    });
    _salvarLista();
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Item "$itemRemovido" removido'),
        action: SnackBarAction(
          label: 'Desfazer',
          onPressed: () {
            if (_ultimoItemRemovido != null && _ultimoIndiceRemovido != null) {
              setState(() {
                itensCompra.insert(
                  _ultimoIndiceRemovido!,
                  _ultimoItemRemovido!,
                );
                itensComprados.insert(
                  _ultimoIndiceRemovido!,
                  _ultimoCompradoRemovido ?? false,
                );
                itensCategoria.insert(
                  _ultimoIndiceRemovido!,
                  _ultimaCategoriaRemovida ?? 'Geral',
                );
              });
              _salvarLista();
            }
          },
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void removerItem(int indice) {
    _removerItemComUndo(indice);
  }

  void marcarComoComprado(int indice, bool comprado) {
    if (indice < 0 || indice >= itensComprados.length) return;
    setState(() {
      itensComprados[indice] = comprado;
    });
    _salvarLista();
    final msg = comprado ? 'Item comprado!' : 'Item desmarcado!';
    _mostrarMensagem(msg);
  }

  void limparLista() {
    if (itensCompra.isEmpty) return;
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Limpar Lista'),
          content: const Text('Tem certeza que deseja remover todos os itens?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  itensCompra.clear();
                  itensComprados.clear();
                  itensCategoria.clear();
                });
                _salvarLista();
                Navigator.of(context).pop();
                _mostrarMensagem('Lista limpa!');
              },
              child: const Text('Limpar', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  Future<bool> _mostrarConfirmacaoRemocao(int indice) async {
    bool confirmar = false;
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Remover Item'),
          content: Text('Remover "${itensCompra[indice]}" da lista?'),
          actions: [
            TextButton(
              onPressed: () {
                confirmar = false;
                Navigator.of(context).pop();
              },
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () {
                confirmar = true;
                Navigator.of(context).pop();
              },
              child: const Text('Remover', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
    return confirmar;
  }

  void mostrarConfirmacaoRemocao(int indice) async {
    final ok = await _mostrarConfirmacaoRemocao(indice);
    if (ok) _removerItemComUndo(indice);
  }

  void _mostrarMensagem(String mensagem) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensagem), duration: const Duration(seconds: 2)),
    );
  }

  Widget _chipFiltro(String label, {required bool selecionado}) {
    return ChoiceChip(
      label: Text(label),
      selected: selecionado,
      onSelected: (_) => setState(() => _filtroCategoria = label),
      selectedColor: Colors.blue.withOpacity(0.2),
    );
  }

  Widget _chipCategoria(String categoria) {
    final color = _corDaCategoria(categoria);
    return Chip(
      label: Text(categoria),
      backgroundColor: color.withOpacity(0.12),
      labelStyle: TextStyle(color: color.shade700),
      side: BorderSide(color: color.withOpacity(0.4)),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  MaterialColor _corDaCategoria(String c) {
    switch (c) {
      case 'Mercado':
        return Colors.indigo;
      case 'Hortifruti':
        return Colors.green;
      case 'Higiene':
        return Colors.purple;
      case 'Limpeza':
        return Colors.teal;
      case 'Bebidas':
        return Colors.orange;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  void dispose() {
    controladorTexto.dispose();
    _ctrlBusca.dispose();
    super.dispose();
  }
}
